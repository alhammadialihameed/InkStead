// SPDX-License-Identifier: GPL-3.0-or-later

//! The per-device CRDT log in `.inkstead/crdt/<device-id>/`.
//!
//! Each device appends only to its own folder, so two devices never write the
//! same file, even when the library sits in a cloud folder. Readers merge the
//! folders of all devices. The file layout is described in
//! `docs/formats/library-format.md`.
//!
//! ```text
//! segment file   "INKSTLOG" (8 bytes), format version u32 LE (= 1), records...
//! record         payload length u32 LE, payload, CRC-32C of the payload u32 LE
//! payload        kind u8, doc id length u16 LE, doc id (UTF-8), data
//! pack file      "INKSTPAK" (8 bytes), format version u32 LE (= 1), records...
//! ```
//!
//! Packs (SYN-03) hold the compacted state of many documents, one `packed`
//! record each (a zstd-compressed Yrs update). The log keeps an index of
//! where each document's records are, so loading a document reads only its
//! own records.

use std::collections::{HashMap, HashSet};
use std::fs::{self, File, OpenOptions};
use std::io::{self, Read, Seek, SeekFrom, Write};
#[cfg(unix)]
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::SystemTime;

use crate::error::{Error, IoContext, Result};
use crate::ids::DeviceId;
use crate::vault::Vault;
use crate::vault::marks::{self, MARKS_DOC, ProtectionMarks};

pub const MAGIC: &[u8; 8] = b"INKSTLOG";
pub const PACK_MAGIC: &[u8; 8] = b"INKSTPAK";
pub const LOG_VERSION: u32 = 1;
const HEADER_LEN: u64 = 12;
const FRAME_OVERHEAD: usize = 4 + 3 + 4;
/// A new segment is started once the current one reaches this size.
pub const MAX_SEGMENT_BYTES: u64 = 8 * 1024 * 1024;

/// Record kinds.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum RecordKind {
    /// A Yrs update (v1 encoding).
    Update = 1,
    /// Reserved. Version history (ORG-12) keeps its versions in documents
    /// of their own instead (see `crate::history`).
    Checkpoint = 2,
    /// The full state of a document as one Yrs update (v1 encoding).
    Snapshot = 3,
    /// In packs: the compacted state of a document, a zstd-compressed Yrs
    /// update (v1 encoding).
    Packed = 4,
    /// A record of an encrypted note (SYN-23): one of the kinds above,
    /// encrypted with the library's record key (see `crate::vault`).
    Sealed = 5,
    /// E5, in packs only, next to a sealed pack record: which original sealed records it was made from, as the pack
    /// record's digest followed by the digests of every original it covers (8 bytes each, little endian), flattened
    /// through earlier packs. Not content: versions without it read and skip it. Holds digests only.
    Sources = 6,
}

/// E5: a `Sources` record's data: the pack record's digest, then every original it covers.
fn encode_sources(pack: u64, originals: &[u64]) -> Vec<u8> {
    let mut out = Vec::with_capacity(8 * (originals.len() + 1));
    out.extend_from_slice(&pack.to_le_bytes());
    for d in originals {
        out.extend_from_slice(&d.to_le_bytes());
    }
    out
}

/// E5: the pack digest and originals of a `Sources` record's data; `None` when it can't be read.
fn decode_sources(data: &[u8]) -> Option<(u64, Vec<u64>)> {
    if data.len() < 16 || !data.len().is_multiple_of(8) {
        return None;
    }
    let mut words = data
        .chunks_exact(8)
        .map(|c| u64::from_le_bytes(c.try_into().unwrap_or_default()));
    let pack = words.next()?;
    Some((pack, words.collect()))
}

fn is_content(kind: u8) -> bool {
    kind == RecordKind::Update as u8
        || kind == RecordKind::Snapshot as u8
        || kind == RecordKind::Packed as u8
        || kind == RecordKind::Sealed as u8
}

/// Called by the log for things the rest of the core reacts to: local
/// changes the sync engine sends, and files the core writes (so they are
/// not mistaken for changes made outside Inkstead).
pub trait LogHooks: Send + Sync {
    /// A local transaction changed `doc_id` (Yrs v1 update). Called inside
    /// the transaction's commit; it must not touch the document.
    fn local_update(&self, doc_id: &str, update: &[u8]);
    /// The core wrote `bytes` to `path` (an absolute path in the library).
    fn file_written(&self, path: &Path, bytes: &[u8]);
    /// Whether the core may write `path` now: not while a change made to
    /// it outside Inkstead waits to be read in (cloud folder mode).
    fn may_write(&self, _path: &Path) -> bool {
        true
    }
}

/// One record read from a segment.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Record {
    pub kind: u8,
    pub doc_id: String,
    pub data: Vec<u8>,
}

/// A record another device wrote, found by [`CrdtLog::read_others`]:
/// `kind` as stored (an update, snapshot, pack or sealed record).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SharedRecord {
    pub kind: u8,
    pub doc_id: String,
    pub data: Vec<u8>,
}

/// CRC-32C (Castagnoli), as used by the log records.
pub fn crc32c(data: &[u8]) -> u32 {
    const TABLE: [u32; 256] = {
        let mut table = [0u32; 256];
        let mut i = 0;
        while i < 256 {
            let mut crc = i as u32;
            let mut bit = 0;
            while bit < 8 {
                crc = if crc & 1 != 0 {
                    (crc >> 1) ^ 0x82F6_3B78
                } else {
                    crc >> 1
                };
                bit += 1;
            }
            table[i] = crc;
            i += 1;
        }
        table
    };
    let mut crc = !0u32;
    for &b in data {
        crc = TABLE[((crc ^ u32::from(b)) & 0xff) as usize] ^ (crc >> 8);
    }
    !crc
}

fn segment_name(n: u32) -> String {
    format!("seg-{n:06}.log")
}

fn segment_number(name: &str) -> Option<u32> {
    name.strip_prefix("seg-")?
        .strip_suffix(".log")?
        .parse()
        .ok()
}

fn pack_name(n: u32) -> String {
    format!("pack-{n:06}.pack")
}

fn pack_number(name: &str) -> Option<u32> {
    name.strip_prefix("pack-")?
        .strip_suffix(".pack")?
        .parse()
        .ok()
}

/// Pack files in a device folder, sorted by number.
fn packs(dir: &Path) -> Result<Vec<(u32, PathBuf)>> {
    let entries = match fs::read_dir(dir) {
        Ok(entries) => entries,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(e).at(dir),
    };
    let mut out = Vec::new();
    for entry in entries {
        let entry = entry.at(dir)?;
        if let Some(n) = entry.file_name().to_str().and_then(pack_number) {
            out.push((n, entry.path()));
        }
    }
    out.sort();
    Ok(out)
}

/// Segment files in a device folder, sorted by number.
fn segments(dir: &Path) -> Result<Vec<(u32, PathBuf)>> {
    let entries = match fs::read_dir(dir) {
        Ok(entries) => entries,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(e) => return Err(e).at(dir),
    };
    let mut out = Vec::new();
    for entry in entries {
        let entry = entry.at(dir)?;
        if let Some(n) = entry.file_name().to_str().and_then(segment_number) {
            out.push((n, entry.path()));
        }
    }
    out.sort();
    Ok(out)
}

/// Parses the records of one segment. Reading stops at the first torn or
/// damaged record (a crash during a write); the second value is the length
/// of the valid prefix of the file.
pub fn parse_segment(bytes: &[u8], path: &Path) -> Result<(Vec<Record>, u64)> {
    let (records, valid) = parse_located(bytes, path, HEADER_LEN)?;
    Ok((records.into_iter().map(|(_, r)| r).collect(), valid))
}

/// Like [`parse_segment`], starting at byte `from` (after the header), and
/// with the offset of each record frame.
fn parse_located(bytes: &[u8], path: &Path, from: u64) -> Result<(Vec<(u64, Record)>, u64)> {
    if bytes.len() < HEADER_LEN as usize {
        // An empty or torn header: nothing valid in the file yet.
        return Ok((Vec::new(), 0));
    }
    if &bytes[..8] != MAGIC && &bytes[..8] != PACK_MAGIC {
        return Err(Error::Format {
            path: path.to_owned(),
            message: "not an Inkstead CRDT log segment".into(),
        });
    }
    let version = u32::from_le_bytes(bytes[8..12].try_into().unwrap_or_default());
    if version > LOG_VERSION {
        return Err(Error::NewerVersion {
            path: path.to_owned(),
            version: u64::from(version),
        });
    }
    let from = from.max(HEADER_LEN);
    Ok(parse_frames(
        bytes.get(from as usize..).unwrap_or_default(),
        from,
    ))
}

/// Parses a tail that starts at a frame boundary in a log with a verified header.
fn parse_frames(bytes: &[u8], from: u64) -> (Vec<(u64, Record)>, u64) {
    let mut records = Vec::new();
    let mut pos = 0;
    while let Some(len_bytes) = bytes.get(pos..pos + 4) {
        let len = u32::from_le_bytes(len_bytes.try_into().unwrap_or_default()) as usize;
        let start = pos + 4;
        let Some(payload) = bytes.get(start..start + len) else {
            break;
        };
        let Some(crc_bytes) = bytes.get(start + len..start + len + 4) else {
            break;
        };
        if crc32c(payload) != u32::from_le_bytes(crc_bytes.try_into().unwrap_or_default()) {
            break;
        }
        let Some(record) = parse_payload(payload) else {
            break;
        };
        records.push((from + pos as u64, record));
        pos = start + len + 4;
    }
    (records, from + pos as u64)
}

fn parse_payload(payload: &[u8]) -> Option<Record> {
    let kind = *payload.first()?;
    let id_len = u16::from_le_bytes(payload.get(1..3)?.try_into().ok()?) as usize;
    let doc_id = std::str::from_utf8(payload.get(3..3 + id_len)?).ok()?;
    Some(Record {
        kind,
        doc_id: doc_id.to_owned(),
        data: payload[3 + id_len..].to_vec(),
    })
}

fn encode_record(kind: RecordKind, doc_id: &str, data: &[u8]) -> Result<Vec<u8>> {
    let id_len = u16::try_from(doc_id.len())
        .map_err(|_| Error::InvalidArgument(format!("document id is too long: {doc_id}")))?;
    let mut payload = Vec::with_capacity(3 + doc_id.len() + data.len());
    payload.push(kind as u8);
    payload.extend_from_slice(&id_len.to_le_bytes());
    payload.extend_from_slice(doc_id.as_bytes());
    payload.extend_from_slice(data);
    let len = u32::try_from(payload.len())
        .map_err(|_| Error::InvalidArgument("CRDT record is larger than 4 GiB".into()))?;
    let mut out = Vec::with_capacity(payload.len() + 8);
    out.extend_from_slice(&len.to_le_bytes());
    out.extend_from_slice(&payload);
    out.extend_from_slice(&crc32c(&payload).to_le_bytes());
    Ok(out)
}

struct Writer {
    file: File,
    number: u32,
    len: u64,
    stamp: FileStamp,
}

/// Where a record frame is: file, byte offset and payload length.
#[derive(Clone, Debug)]
struct Loc {
    file: Arc<PathBuf>,
    offset: u64,
    len: u32,
    kind: u8,
    doc: Arc<str>,
    data_hash: blake3::Hash,
    /// E5: for a sealed record, a short digest of its stored bytes (the same on every device that holds it); 0
    /// otherwise.
    digest: u64,
}

impl Loc {
    fn file_order(&self) -> (bool, u32, u64) {
        let name = self
            .file
            .file_name()
            .and_then(|name| name.to_str())
            .unwrap_or_default();
        match segment_number(name) {
            Some(number) => (true, number, self.offset),
            None => (false, pack_number(name).unwrap_or_default(), self.offset),
        }
    }

    fn read(&self, file: &mut File) -> Result<Option<Vec<u8>>> {
        let mut frame = vec![0; self.len as usize + 8];
        match file
            .seek(SeekFrom::Start(self.offset))
            .and_then(|_| file.read_exact(&mut frame))
        {
            Ok(()) => {}
            Err(e) if e.kind() == std::io::ErrorKind::UnexpectedEof => return Ok(None),
            Err(e) => return Err(e).at(self.file.as_ref()),
        }
        let len = u32::from_le_bytes(frame[..4].try_into().unwrap_or_default());
        let crc = u32::from_le_bytes(frame[frame.len() - 4..].try_into().unwrap_or_default());
        let payload = &frame[4..frame.len() - 4];
        if len != self.len || crc32c(payload) != crc {
            return Ok(None);
        }
        let Some(record) = parse_payload(payload) else {
            return Ok(None);
        };
        let hash = blake3::hash(&record.data);
        Ok(
            (record.kind == self.kind && record.doc_id == *self.doc && hash == self.data_hash)
                .then_some(record.data),
        )
    }
}

/// E5: a short digest of a sealed record's stored bytes, which an opening records for every sealed record it saw.
fn record_digest(kind: u8, data: &[u8]) -> u64 {
    if kind != RecordKind::Sealed as u8 {
        return 0;
    }
    let hash = blake3::hash(data);
    u64::from_le_bytes(hash.as_bytes()[..8].try_into().unwrap_or_default())
}

type CheckedRecords = (Vec<Loc>, Vec<Vec<u8>>, HashMap<u64, Vec<u64>>);

#[cfg(windows)]
mod win_file_id {
    use std::ffi::c_void;
    use std::fs::File;
    use std::os::windows::io::AsRawHandle;

    const FSCTL_READ_FILE_USN_DATA: u32 = 0x0009_00EB;

    #[repr(C)]
    #[derive(Default)]
    struct FileTime {
        low: u32,
        high: u32,
    }

    #[repr(C)]
    #[derive(Default)]
    struct ByHandleFileInformation {
        file_attributes: u32,
        creation_time: FileTime,
        last_access_time: FileTime,
        last_write_time: FileTime,
        volume_serial_number: u32,
        file_size_high: u32,
        file_size_low: u32,
        number_of_links: u32,
        file_index_high: u32,
        file_index_low: u32,
    }

    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetFileInformationByHandle(file: *mut c_void, info: *mut ByHandleFileInformation)
        -> i32;

        fn DeviceIoControl(
            device: *mut c_void,
            io_control_code: u32,
            in_buffer: *const c_void,
            in_buffer_size: u32,
            out_buffer: *mut c_void,
            out_buffer_size: u32,
            bytes_returned: *mut u32,
            overlapped: *mut c_void,
        ) -> i32;
    }

    /// Returns `(volume_serial, file_index)` and the NTFS/ReFS USN when supported.
    /// Volumes without an active USN journal return `None` for the USN so callers
    /// fall back to byte-level digest verification.
    pub(super) fn query(file: &File) -> (Option<(u32, u64)>, Option<i64>) {
        let handle = file.as_raw_handle();
        let mut info = ByHandleFileInformation::default();
        // SAFETY: `handle` is borrowed from a live `File` and `info` is valid for writes.
        let identity = if unsafe { GetFileInformationByHandle(handle, &mut info) } != 0 {
            let index = (u64::from(info.file_index_high) << 32) | u64::from(info.file_index_low);
            Some((info.volume_serial_number, index))
        } else {
            None
        };

        let mut buf = [0u8; 1024];
        let mut returned = 0u32;
        // SAFETY: `handle` is live, `buf` is writable for `buf.len()` bytes, and `returned` is valid.
        let ok = unsafe {
            DeviceIoControl(
                handle,
                FSCTL_READ_FILE_USN_DATA,
                std::ptr::null(),
                0,
                buf.as_mut_ptr().cast::<c_void>(),
                buf.len() as u32,
                &mut returned,
                std::ptr::null_mut(),
            )
        };
        let usn = if ok != 0 {
            parse_usn(&buf[..(returned as usize).min(buf.len())])
        } else {
            None
        };
        (identity, usn)
    }

    fn parse_usn(buf: &[u8]) -> Option<i64> {
        if buf.len() < 8 {
            return None;
        }
        let major = u16::from_le_bytes([buf[4], buf[5]]);
        let offset = match major {
            2 => 24,
            3 => 40,
            _ => return None,
        };
        let bytes: [u8; 8] = buf.get(offset..offset + 8)?.try_into().ok()?;
        let usn = i64::from_le_bytes(bytes);
        (usn != 0).then_some(usn)
    }
}

#[derive(Clone, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub(crate) struct FileStamp {
    len: u64,
    modified: Option<SystemTime>,
    #[cfg(unix)]
    identity: (u64, u64),
    #[cfg(unix)]
    changed: (i64, i64),
    #[cfg(windows)]
    #[serde(default)]
    identity: Option<(u32, u64)>,
    #[cfg(windows)]
    #[serde(default)]
    usn: Option<i64>,
}

impl FileStamp {
    pub(crate) fn is_empty(&self) -> bool {
        self.len == 0
    }

    #[cfg(not(windows))]
    fn from_metadata(metadata: &fs::Metadata) -> Self {
        Self {
            len: metadata.len(),
            modified: metadata.modified().ok(),
            #[cfg(unix)]
            identity: (metadata.dev(), metadata.ino()),
            #[cfg(unix)]
            changed: (metadata.ctime(), metadata.ctime_nsec()),
        }
    }

    fn from_file(file: &File) -> io::Result<Self> {
        let metadata = file.metadata()?;
        #[cfg(windows)]
        {
            let (identity, usn) = win_file_id::query(file);
            Ok(Self {
                len: metadata.len(),
                modified: metadata.modified().ok(),
                identity,
                usn,
            })
        }
        #[cfg(not(windows))]
        {
            Ok(Self::from_metadata(&metadata))
        }
    }

    pub(crate) fn from_path(path: &Path) -> io::Result<Self> {
        #[cfg(windows)]
        {
            use std::os::windows::fs::OpenOptionsExt;

            const FILE_READ_ATTRIBUTES: u32 = 0x80;
            const FILE_SHARE_ALL: u32 = 0x1 | 0x2 | 0x4;
            let file = OpenOptions::new()
                .access_mode(FILE_READ_ATTRIBUTES)
                .share_mode(FILE_SHARE_ALL)
                .open(path)?;
            Self::from_file(&file)
        }
        #[cfg(not(windows))]
        {
            fs::metadata(path).map(|metadata| Self::from_metadata(&metadata))
        }
    }

    fn unchanged(&self, current: &Self) -> bool {
        #[cfg(unix)]
        {
            self == current
        }
        #[cfg(windows)]
        {
            self.identity.is_some() && self.usn.is_some() && self == current
        }
        #[cfg(not(any(unix, windows)))]
        {
            let _ = current;
            false
        }
    }

    fn same_file(&self, current: &Self) -> bool {
        #[cfg(unix)]
        {
            self.identity == current.identity
        }
        #[cfg(windows)]
        {
            self.identity.is_some() && self.identity == current.identity
        }
        #[cfg(not(any(unix, windows)))]
        {
            let _ = current;
            false
        }
    }
}

/// The validated generation of a file at the last frame boundary. Persisted for shared ingestion.
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
pub struct FileCursor {
    stamp: FileStamp,
    done: u64,
    hash: [u8; 32],
    last_crc: Option<u32>,
}

impl FileCursor {
    // A provider can overwrite an earlier frame and grow the same file. The last CRC is a quick check,
    // and hashing the prefix also checks frames before it without parsing them again.
    fn append_prefix(
        &self,
        file: &mut File,
        stamp: &FileStamp,
    ) -> io::Result<Option<blake3::Hasher>> {
        if !self.stamp.same_file(stamp) || stamp.len <= self.stamp.len || self.done < HEADER_LEN {
            return Ok(None);
        }
        if let Some(expected) = self.last_crc {
            file.seek(SeekFrom::Start(self.done - 4))?;
            let mut crc = [0; 4];
            if file.read(&mut crc)? != crc.len() || u32::from_le_bytes(crc) != expected {
                return Ok(None);
            }
        }
        file.seek(SeekFrom::Start(0))?;
        let mut prefix = blake3::Hasher::new();
        let read = io::copy(&mut (&mut *file).take(self.done), &mut prefix)?;
        Ok((read == self.done && *prefix.finalize().as_bytes() == self.hash).then_some(prefix))
    }
}

struct FileScan {
    from: u64,
    cursor: FileCursor,
    prefix: blake3::Hasher,
    records: Vec<(u64, Record)>,
}

fn scan_file(file: &mut File, path: &Path, known: Option<&FileCursor>) -> Result<Option<FileScan>> {
    loop {
        let stamp = FileStamp::from_file(file).at(path)?;
        if known.is_some_and(|known| known.stamp.unchanged(&stamp)) {
            return Ok(None);
        }
        let (from, mut prefix) = match known {
            Some(known) => match known.append_prefix(file, &stamp).at(path)? {
                Some(prefix) => (known.done, prefix),
                None => (0, blake3::Hasher::new()),
            },
            None => (0, blake3::Hasher::new()),
        };
        let mut bytes = Vec::new();
        file.seek(SeekFrom::Start(from)).at(path)?;
        (&mut *file)
            .take(stamp.len - from)
            .read_to_end(&mut bytes)
            .at(path)?;
        if stamp != FileStamp::from_file(file).at(path)? {
            continue;
        }
        // When platform metadata cannot prove an unchanged file (such as a Windows volume
        // without a USN journal), only a byte-for-byte match confirms the same generation.
        if from == 0
            && let Some(known) = known
            && known.stamp == stamp
            && known.done == stamp.len
            && known.hash == *blake3::hash(&bytes).as_bytes()
        {
            return Ok(None);
        }
        let (records, done) = if from == 0 {
            parse_located(&bytes, path, HEADER_LEN)?
        } else {
            parse_frames(&bytes, from)
        };
        let valid = &bytes[..(done - from) as usize];
        prefix.update(valid);
        let last_crc = if !records.is_empty() {
            Some(u32::from_le_bytes(
                valid[valid.len() - 4..].try_into().unwrap_or_default(),
            ))
        } else if from != 0 {
            known.and_then(|known| known.last_crc)
        } else {
            None
        };
        let cursor = FileCursor {
            stamp,
            done,
            hash: *prefix.finalize().as_bytes(),
            last_crc,
        };
        return Ok(Some(FileScan {
            from,
            cursor,
            prefix,
            records,
        }));
    }
}

struct IndexedFile {
    path: Arc<PathBuf>,
    cursor: FileCursor,
    prefix: blake3::Hasher,
    sources: HashMap<u64, Vec<u64>>,
}

#[cfg(test)]
pub(crate) struct CompactionDelivery {
    pub root: PathBuf,
    pub doc: String,
    pub sealed: Vec<u8>,
}

#[cfg(test)]
pub(crate) static COMPACTION_DELIVERIES: Mutex<Vec<CompactionDelivery>> = Mutex::new(Vec::new());

#[cfg(test)]
pub(crate) struct MidCompactionDelivery {
    pub root: PathBuf,
    pub peer: String,
    pub doc: String,
    pub sealed: Option<Vec<u8>>,
    pub plain: Option<Vec<u8>>,
}

#[cfg(test)]
pub(crate) static MID_COMPACTION_DELIVERIES: Mutex<Vec<MidCompactionDelivery>> =
    Mutex::new(Vec::new());

/// Bounded retries when a concurrent log update invalidates a compaction pass.
const MAX_COMPACT_ATTEMPTS: usize = 5;

enum CompactOutcome {
    Idle,
    Retry,
    Packed(usize),
}

/// Which records of which files are known.
#[derive(Default)]
struct Index {
    files: HashMap<PathBuf, IndexedFile>,
    docs: HashMap<String, Vec<Loc>>,
    sealings_by_item: HashMap<String, Vec<Loc>>,
    /// E5: for each sealed pack record's digest, the original sealed records it covers (from `Sources` records).
    sources: HashMap<u64, Vec<u64>>,
    built: bool,
    generation: u64,
}

impl Index {
    fn locs(&self, doc: &str) -> &[Loc] {
        self.docs.get(doc).map(Vec::as_slice).unwrap_or_default()
    }

    fn item_sealings(&self, doc: &str) -> &[Loc] {
        crate::vault::item_of(doc)
            .and_then(|item| self.sealings_by_item.get(item))
            .map(Vec::as_slice)
            .unwrap_or_default()
    }

    fn revision(&self, doc: &str) -> u64 {
        let mut h = blake3::Hasher::new();
        for loc in self.locs(doc) {
            h.update(loc.file.as_os_str().as_encoded_bytes());
            h.update(&loc.offset.to_le_bytes());
            h.update(&loc.len.to_le_bytes());
            h.update(&self.files[loc.file.as_ref()].cursor.hash);
        }
        let bytes = h.finalize();
        u64::from_le_bytes(bytes.as_bytes()[..8].try_into().unwrap_or_default())
    }

    fn protection_marks(&self) -> Result<Arc<ProtectionMarks>> {
        marks::protection_marks(self.revision(MARKS_DOC), || {
            self.locs(MARKS_DOC)
                .iter()
                .map(|loc| {
                    let mut file = File::open(loc.file.as_ref()).at(loc.file.as_ref())?;
                    let data = loc.read(&mut file)?.ok_or_else(|| Error::Format {
                        path: loc.file.as_ref().clone(),
                        message: "protection marks changed during refresh".into(),
                    })?;
                    if loc.kind == RecordKind::Packed as u8 {
                        zstd::bulk::decompress(&data, 1 << 30).map_err(|error| Error::Format {
                            path: loc.file.as_ref().clone(),
                            message: format!("damaged marks record: {error}"),
                        })
                    } else {
                        Ok(data)
                    }
                })
                .collect()
        })
    }

    fn forget_file(&mut self, path: &Path) {
        if self.files.remove(path).is_some() {
            self.docs.retain(|_, locs| {
                locs.retain(|loc| loc.file.as_path() != path);
                !locs.is_empty()
            });
            self.sealings_by_item.retain(|_, locs| {
                locs.retain(|loc| loc.file.as_path() != path);
                !locs.is_empty()
            });
        }
    }

    fn rebuild_sources(&mut self, files: &[PathBuf]) {
        self.sources.clear();
        for path in files {
            if let Some(file) = self.files.get(path) {
                self.sources.extend(
                    file.sources
                        .iter()
                        .map(|(pack, originals)| (*pack, originals.clone())),
                );
            }
        }
    }

    fn add_record(
        &mut self,
        file: &mut IndexedFile,
        offset: u64,
        kind: u8,
        doc: &str,
        data: &[u8],
    ) {
        if kind == RecordKind::Sources as u8 {
            if let Some((pack, originals)) = decode_sources(data) {
                file.sources.insert(pack, originals);
            }
            return;
        }
        if !is_content(kind) {
            return;
        }
        let loc = Loc {
            file: Arc::clone(&file.path),
            offset,
            len: (3 + doc.len() + data.len()) as u32,
            kind,
            doc: Arc::from(doc),
            data_hash: blake3::hash(data),
            digest: record_digest(kind, data),
        };
        if kind == RecordKind::Sealed as u8
            && let Some(item) = crate::vault::item_of(doc)
        {
            self.sealings_by_item
                .entry(item.to_owned())
                .or_default()
                .push(loc.clone());
        }
        self.docs.entry(doc.to_owned()).or_default().push(loc);
    }

    fn update_file(&mut self, path: &Path) -> Result<bool> {
        let mut file = match File::open(path) {
            Ok(file) => file,
            Err(e) if e.kind() == io::ErrorKind::NotFound => {
                let known = self.files.contains_key(path);
                self.forget_file(path);
                return Ok(known);
            }
            Err(e) => return Err(e).at(path),
        };
        let known = self.files.get(path).map(|known| &known.cursor);
        let Some(scan) = scan_file(&mut file, path, known)? else {
            return Ok(false);
        };
        if scan.from == 0 {
            self.forget_file(path);
        }
        let old = self.files.remove(path);
        let (key, sources) = old.map_or_else(
            || (Arc::new(path.to_owned()), HashMap::new()),
            |old| (old.path, old.sources),
        );
        let mut indexed = IndexedFile {
            path: key,
            cursor: scan.cursor,
            prefix: scan.prefix,
            sources,
        };
        for (offset, record) in scan.records {
            self.add_record(
                &mut indexed,
                offset,
                record.kind,
                &record.doc_id,
                &record.data,
            );
        }
        self.files.insert(path.to_owned(), indexed);
        Ok(true)
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub(crate) enum Protection {
    Plain,
    Sealed,
    Pending,
}

struct ProtectionView {
    marks: Arc<ProtectionMarks>,
    sources: HashMap<u64, Vec<u64>>,
    complete: bool,
    pending: Vec<MigrationCandidate>,
}

impl ProtectionView {
    fn sealing_unopened(&self, doc: &str, locs: &[Loc]) -> bool {
        crate::vault::item_of(doc).is_some_and(|item| self.marks.sealed.contains(item))
            || (locs.iter().any(|loc| loc.kind == RecordKind::Sealed as u8)
                && !proven(doc, &self.marks.opened, locs, &self.sources))
    }

    fn has_new_sealing(&self, doc: &str, locs: &[Loc]) -> bool {
        let Some(item) = crate::vault::item_of(doc) else {
            return false;
        };
        self.pending.iter().any(|candidate| {
            candidate.digests.get(item).is_some_and(|seen| {
                locs.iter().any(|loc| {
                    loc.kind == RecordKind::Sealed as u8
                        && !proves_digest(seen, loc.digest, &self.sources)
                })
            })
        })
    }

    fn has_protection_evidence(&self, vault: &Vault, index: &Index) -> bool {
        vault.is_set_up()
            || vault.has_sealed()
            || !self.marks.sealed.is_empty()
            || !self.marks.opened.is_empty()
            || !index.sealings_by_item.is_empty()
    }

    /// A protected set entry (including encrypted ancestors), an outstanding sealing mark, or any
    /// sealed record for any document of the item without a covering opening requires encryption.
    /// So does a newer sealing outside
    /// a pending migration's proof. Notebook protection applies to its pages. Incomplete evidence
    /// or unknown ownership defers the write. Without a vault, only independent log evidence is used.
    fn decide(
        &self,
        vault: Option<&Vault>,
        index: &Index,
        doc: &str,
        classified: bool,
    ) -> Protection {
        let requires_sealing = |doc: &str| {
            let locs = index.item_sealings(doc);
            vault.is_some_and(|vault| vault.is_sealed(doc))
                || self.sealing_unopened(doc, locs)
                || self.has_new_sealing(doc, locs)
        };
        if requires_sealing(doc)
            || vault
                .and_then(|vault| vault.notebook_of_page(doc))
                .is_some_and(|book| requires_sealing(&book))
        {
            Protection::Sealed
        } else if crate::vault::item_of(doc).is_some()
            && (!self.complete
                || (!classified
                    && vault.is_some_and(|vault| self.has_protection_evidence(vault, index))))
        {
            Protection::Pending
        } else {
            Protection::Plain
        }
    }
}

/// Size of the log, for diagnostics and compaction.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct LogStats {
    /// Bytes in this device's segments.
    pub own_segment_bytes: u64,
    /// Records in this device's segments.
    pub own_records: u64,
    /// Bytes in this device's packs.
    pub own_pack_bytes: u64,
    /// Bytes in every device folder.
    pub total_bytes: u64,
}

/// The records and sealing proof a legacy migration selected, kept locally while it awaits a retry.
#[derive(Clone, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub(crate) struct MigrationCandidate {
    pub primary: String,
    pub docs: Vec<String>,
    pub digests: HashMap<String, HashSet<u64>>,
}

/// Reads all device logs of a library and appends to this device's log.
pub struct CrdtLog {
    #[cfg(test)]
    pub(crate) fail_sealed_append: std::sync::atomic::AtomicBool,
    live_ink: Arc<Mutex<HashMap<String, usize>>>,
    root: PathBuf,
    device: DeviceId,
    writer: Mutex<Option<Writer>>,
    index: Mutex<Index>,
    migration_pending: Mutex<Vec<MigrationCandidate>>,
    hooks: OnceLock<Arc<dyn LogHooks>>,
    vault: Arc<Vault>,
}

/// Independent notebook handles and page editors can outlive the shared
/// notebook handle. Count loaded documents until the last owner drops.
pub(crate) struct LiveInk {
    counts: Arc<Mutex<HashMap<String, usize>>>,
    id: String,
}
impl Drop for LiveInk {
    fn drop(&mut self) {
        let mut counts = self.counts.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(n) = counts.get_mut(&self.id) {
            *n -= 1;
            if *n == 0 {
                counts.remove(&self.id);
            }
        }
    }
}

impl CrdtLog {
    pub(crate) fn track_ink(&self, id: &str) -> Option<LiveInk> {
        if !id.starts_with("book:") && !id.starts_with("page:") {
            return None;
        }
        let mut counts = self.live_ink.lock().unwrap_or_else(|e| e.into_inner());
        *counts.entry(id.to_owned()).or_default() += 1;
        Some(LiveInk {
            counts: Arc::clone(&self.live_ink),
            id: id.to_owned(),
        })
    }

    pub(crate) fn ink_is_open(&self, id: &str) -> bool {
        self.live_ink
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .contains_key(id)
    }

    /// `root` is the `.inkstead/crdt/` folder.
    pub fn new(root: PathBuf, device: DeviceId) -> Self {
        CrdtLog {
            #[cfg(test)]
            fail_sealed_append: Default::default(),
            live_ink: Default::default(),
            root,
            device,
            writer: Mutex::new(None),
            index: Mutex::new(Index::default()),
            migration_pending: Mutex::default(),
            hooks: OnceLock::new(),
            vault: Arc::default(),
        }
    }

    /// The keys and sealed set for encrypted notes.
    pub fn vault(&self) -> &Arc<Vault> {
        &self.vault
    }

    pub fn device(&self) -> &DeviceId {
        &self.device
    }

    /// The `.inkstead/crdt/` folder that holds every device's folder.
    pub(crate) fn root(&self) -> &Path {
        &self.root
    }

    /// Installs the hooks; only the first call counts.
    pub fn set_hooks(&self, hooks: Arc<dyn LogHooks>) {
        let _ = self.hooks.set(hooks);
    }

    pub(crate) fn hooks(&self) -> Option<&Arc<dyn LogHooks>> {
        self.hooks.get()
    }

    /// Whether a note's file may be written now (see [`LogHooks::may_write`]).
    pub(crate) fn may_write(&self, path: &Path) -> bool {
        self.hooks.get().is_none_or(|h| h.may_write(path))
    }

    /// Tells the hooks that the core wrote a file.
    pub(crate) fn wrote_file(&self, path: &Path, bytes: &[u8]) {
        if let Some(h) = self.hooks.get() {
            h.file_written(path, bytes);
        }
    }

    fn device_dir(&self) -> PathBuf {
        self.root.join(self.device.as_str())
    }

    fn open_writer(&self) -> Result<Writer> {
        let dir = self.device_dir();
        fs::create_dir_all(&dir).at(&dir)?;
        if let Some((number, path)) = segments(&dir)?.pop() {
            let mut bytes = Vec::new();
            File::open(&path)
                .and_then(|mut f| f.read_to_end(&mut bytes))
                .at(&path)?;
            let (_, valid) = parse_segment(&bytes, &path)?;
            if (HEADER_LEN..MAX_SEGMENT_BYTES).contains(&valid) {
                let file = OpenOptions::new().write(true).open(&path).at(&path)?;
                // Drop a record torn by a crash, so new records follow valid ones.
                if valid < bytes.len() as u64 {
                    file.set_len(valid).at(&path)?;
                }
                let stamp = FileStamp::from_file(&file).at(&path)?;
                let mut writer = Writer {
                    file,
                    number,
                    len: valid,
                    stamp,
                };
                writer.file.seek(SeekFrom::Start(valid)).at(&path)?;
                return Ok(writer);
            }
            if valid < HEADER_LEN {
                return self.create_segment(number);
            }
            return self.create_segment(number + 1);
        }
        self.create_segment(1)
    }

    fn create_segment(&self, number: u32) -> Result<Writer> {
        let path = self.device_dir().join(segment_name(number));
        let mut file = File::create(&path).at(&path)?;
        let mut header = MAGIC.to_vec();
        header.extend_from_slice(&LOG_VERSION.to_le_bytes());
        file.write_all(&header).at(&path)?;
        file.sync_data().at(&path)?;
        let stamp = FileStamp::from_file(&file).at(&path)?;
        Ok(Writer {
            file,
            number,
            len: HEADER_LEN,
            stamp,
        })
    }

    /// Appends one record and syncs it to disk. The records of an
    /// encrypted note are sealed; that fails with `Locked` while the
    /// library is locked.
    pub fn append(&self, kind: RecordKind, doc_id: &str, data: &[u8]) -> Result<()> {
        let mut writer = self.writer.lock().unwrap_or_else(|e| e.into_inner());
        if kind != RecordKind::Sealed && is_content(kind as u8) {
            return self.write_content(
                &mut writer,
                kind,
                doc_id,
                data,
                self.protection(doc_id, true)?,
            );
        }
        self.append_raw_locked(&mut writer, kind, doc_id, data)
    }

    pub(crate) fn append_plain_snapshot(&self, doc: &str, data: &[u8]) -> Result<()> {
        let mut writer = self.writer.lock().unwrap_or_else(|e| e.into_inner());
        match self.protection(doc, true)? {
            Protection::Plain => self.append_raw_locked(&mut writer, RecordKind::Update, doc, data),
            Protection::Sealed => Ok(()),
            Protection::Pending => Err(Error::Locked),
        }
    }

    fn write_content(
        &self,
        writer: &mut Option<Writer>,
        kind: RecordKind,
        doc: &str,
        data: &[u8],
        protection: Protection,
    ) -> Result<()> {
        match protection {
            Protection::Plain => self.append_raw_locked(writer, kind, doc, data),
            Protection::Sealed => {
                let sealed = self.vault.seal(doc, kind as u8, data)?;
                self.append_raw_locked(writer, RecordKind::Sealed, doc, &sealed)
            }
            Protection::Pending => Err(Error::Locked),
        }
    }

    /// Appends an incoming edit or keeps it encrypted until its protection can be applied.
    pub fn append_remote(&self, doc_id: &str, data: &[u8]) -> Result<()> {
        self.append_incoming(doc_id, data, true).map(|_| ())
    }

    pub(crate) fn append_incoming(&self, doc: &str, data: &[u8], classified: bool) -> Result<bool> {
        let mut writer = self.writer.lock().unwrap_or_else(|e| e.into_inner());
        let protection = self
            .protection(doc, classified)
            .unwrap_or(Protection::Pending);
        match self.write_content(&mut writer, RecordKind::Update, doc, data, protection) {
            Ok(()) => Ok(true),
            Err(Error::Locked) if self.vault.is_set_up() => {
                self.store_locked_update(doc, data)?;
                self.vault.mark_pending(doc);
                Ok(false)
            }
            Err(error) => Err(error),
        }
    }

    /// Where updates that arrived while locked wait: in this device's folder, never read as log records.
    fn locked_dir(&self) -> PathBuf {
        self.device_dir().join(LOCKED_DIR)
    }

    /// Keeps an update that arrived while locked, encrypted to the library's public key (no unlock needed).
    pub(crate) fn store_locked_update(&self, doc_id: &str, data: &[u8]) -> Result<()> {
        let mut plain = Vec::with_capacity(4 + doc_id.len() + data.len());
        plain.extend_from_slice(&(doc_id.len() as u32).to_le_bytes());
        plain.extend_from_slice(doc_id.as_bytes());
        plain.extend_from_slice(data);
        let sealed = self.vault.encrypt_file(&plain)?;
        let dir = self.locked_dir();
        fs::create_dir_all(&dir).at(&dir)?;
        let n = LOCKED_COUNTER.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        let path = dir.join(format!("{:016}-{:08}.age", crate::util::now_ms(), n));
        crate::util::write_atomic_raw(&path, &sealed)
    }

    /// After an unlock: every update kept while locked is sealed into the log, in the order it came, and only then is
    /// its kept copy removed. Each file is handled on its own: one that can't be read, decrypted, appended or removed
    /// stays where it is, and the others still go in. It never fails, so an unlock never fails because of it. A remove
    /// that fails after a good append appends the update again next time, which is harmless (Yrs updates are
    /// idempotent). Returns how many went in and how many stay.
    pub fn seal_locked_updates(&self) -> LockedUpdates {
        self.seal_locked_updates_when(|_| true)
    }

    pub(crate) fn seal_locked_updates_when(&self, known: impl Fn(&str) -> bool) -> LockedUpdates {
        let dir = self.locked_dir();
        let mut files: Vec<PathBuf> = match fs::read_dir(&dir) {
            Ok(entries) => entries
                .filter_map(|e| e.ok())
                .map(|e| e.path())
                .filter(|p| p.extension().is_some_and(|x| x == "age"))
                .collect(),
            Err(_) => return LockedUpdates::default(),
        };
        files.sort();
        let mut out = LockedUpdates::default();
        for path in files {
            if self.seal_locked_update(&path, &known).is_ok() {
                out.sealed += 1;
            } else {
                out.kept += 1;
            }
        }
        out
    }

    /// One kept update: read, decrypted, appended sealed, then its file removed.
    fn seal_locked_update(&self, path: &Path, known: &impl Fn(&str) -> bool) -> Result<()> {
        let bytes = fs::read(path).at(path)?;
        let plain = self.vault.decrypt_file(&bytes, path)?;
        let damaged = || Error::Format {
            path: path.to_owned(),
            message: "damaged kept update".into(),
        };
        let len = plain
            .get(..4)
            .map(|b| u32::from_le_bytes([b[0], b[1], b[2], b[3]]) as usize)
            .ok_or_else(damaged)?;
        let doc = plain.get(4..4 + len).ok_or_else(damaged)?;
        let data = plain.get(4 + len..).ok_or_else(damaged)?;
        let doc_id = std::str::from_utf8(doc).map_err(|_| damaged())?;
        let mut writer = self.writer.lock().unwrap_or_else(|e| e.into_inner());
        let protection = self.protection(doc_id, known(doc_id))?;
        self.write_content(&mut writer, RecordKind::Update, doc_id, data, protection)?;
        self.vault.mark_pending(doc_id);
        fs::remove_file(path).at(path)
    }

    /// Appends a record sealed elsewhere, as it came.
    pub fn append_sealed(&self, doc_id: &str, sealed: &[u8]) -> Result<()> {
        self.append_raw(RecordKind::Sealed, doc_id, sealed)
    }

    fn append_raw(&self, kind: RecordKind, doc_id: &str, data: &[u8]) -> Result<()> {
        let mut writer = self.writer.lock().unwrap_or_else(|e| e.into_inner());
        self.append_raw_locked(&mut writer, kind, doc_id, data)
    }

    fn append_raw_locked(
        &self,
        writer: &mut Option<Writer>,
        kind: RecordKind,
        doc_id: &str,
        data: &[u8],
    ) -> Result<()> {
        #[cfg(test)]
        if kind == RecordKind::Sealed
            && self
                .fail_sealed_append
                .load(std::sync::atomic::Ordering::Relaxed)
        {
            return Err(std::io::Error::other("injected sealed append failure")).at(&self.root);
        }
        let record = encode_record(kind, doc_id, data)?;
        let current = writer.as_ref().is_some_and(|writer| {
            let path = self.device_dir().join(segment_name(writer.number));
            FileStamp::from_path(&path).is_ok_and(|stamp| writer.stamp == stamp)
        });
        if !current {
            *writer = Some(self.open_writer()?);
        }
        if let Some(w) = writer.as_ref()
            && w.len + record.len() as u64 > MAX_SEGMENT_BYTES
            && w.len > HEADER_LEN
        {
            let next = w.number + 1;
            *writer = Some(self.create_segment(next)?);
        }
        let path = self.device_dir();
        let Some(w) = writer.as_mut() else {
            unreachable!("writer was opened above");
        };
        let path = path.join(segment_name(w.number));
        // A refresh cannot index the frame while the append updates its generation.
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        if let Err(e) = w.file.write_all(&record).and_then(|_| w.file.sync_data()) {
            *writer = None;
            return Err(e).at(path);
        }
        let start = w.len;
        w.len += record.len() as u64;
        let stamp = FileStamp::from_file(&w.file).at(&path)?;
        if index.built {
            let can_add = index.files.get(&path).is_some_and(|known| {
                known.cursor.done == start && known.cursor.stamp.unchanged(&w.stamp)
            });
            if can_add {
                let mut known = index.files.remove(&path).expect("checked above");
                known.prefix.update(&record);
                known.cursor = FileCursor {
                    stamp: stamp.clone(),
                    done: w.len,
                    hash: *known.prefix.finalize().as_bytes(),
                    last_crc: Some(u32::from_le_bytes(
                        record[record.len() - 4..].try_into().unwrap_or_default(),
                    )),
                };
                index.add_record(&mut known, start, kind as u8, doc_id, data);
                index.files.insert(path.clone(), known);
                if kind == RecordKind::Sources {
                    index.rebuild_sources(&self.all_files()?);
                }
            } else if index.update_file(&path)? {
                index.rebuild_sources(&self.all_files()?);
            }
        }
        w.stamp = stamp;
        Ok(())
    }

    /// Reads records written since the last call (by this or another device
    /// in a shared folder) into the index.
    pub fn refresh(&self) -> Result<()> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)
    }

    fn refresh_locked(&self, index: &mut Index) -> Result<()> {
        if let Err(error) = self.refresh_files(index) {
            // A partial refresh cannot leave any of its old pack proofs usable.
            *index = Index {
                generation: index.generation.wrapping_add(1),
                ..Index::default()
            };
            return Err(error);
        }
        Ok(())
    }

    fn refresh_files(&self, index: &mut Index) -> Result<()> {
        let files = self.all_files()?;
        let present: HashSet<_> = files.iter().collect();
        let missing: Vec<_> = index
            .files
            .keys()
            .filter(|path| !present.contains(path))
            .cloned()
            .collect();
        let mut changed = !missing.is_empty();
        for path in missing {
            index.forget_file(&path);
        }
        for path in &files {
            changed |= index.update_file(path)?;
        }
        if changed {
            index.rebuild_sources(&files);
            index.generation = index.generation.wrapping_add(1);
        }
        index.built = true;
        Ok(())
    }

    fn protection_view(&self, index: &Index) -> Result<ProtectionView> {
        let marks = index.protection_marks()?;
        let sources = with_synced_packs(&index.sources, &marks.packs);
        let complete = index
            .files
            .values()
            .all(|file| file.cursor.done == file.cursor.stamp.len);
        Ok(ProtectionView {
            marks,
            sources,
            complete,
            pending: self.migration_pending(),
        })
    }

    pub(crate) fn protection_marks(&self) -> Result<Arc<ProtectionMarks>> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        index.protection_marks()
    }

    pub(crate) fn protection(&self, doc: &str, classified: bool) -> Result<Protection> {
        if crate::vault::item_of(doc).is_none() {
            return Ok(Protection::Plain);
        }
        self.with_protection(|view, index| view.decide(Some(&self.vault), index, doc, classified))
    }

    /// Makes decisions for known documents against the same refreshed view.
    pub(crate) fn classified_protections<'a>(
        &self,
        docs: impl IntoIterator<Item = &'a str>,
    ) -> Result<Vec<Protection>> {
        self.with_protection(|view, index| {
            docs.into_iter()
                .map(|doc| view.decide(Some(&self.vault), index, doc, true))
                .collect()
        })
    }

    /// Reads evidence for the folder tree without reusing protection inferred from that tree.
    pub(crate) fn recorded_protections<'a>(
        &self,
        docs: impl IntoIterator<Item = &'a str>,
    ) -> Result<Vec<Protection>> {
        self.with_protection(|view, index| {
            docs.into_iter()
                .map(|doc| view.decide(None, index, doc, true))
                .collect()
        })
    }

    fn with_protection<T>(&self, f: impl FnOnce(&ProtectionView, &Index) -> T) -> Result<T> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        let view = self.protection_view(&index)?;
        Ok(f(&view, &index))
    }

    /// Checks whether a document can be written before a caller creates its files or directories.
    pub(crate) fn require_document_write(&self, doc: &str) -> Result<Protection> {
        let protection = self.protection(doc, true)?;
        match protection {
            Protection::Plain => Ok(protection),
            Protection::Sealed if self.vault.is_unlocked() => Ok(protection),
            _ => Err(Error::Locked),
        }
    }

    /// Refreshes the decision and keeps it stable against this log's writers
    /// until the destination has been committed.
    pub(crate) fn with_file_protection<T>(
        &self,
        docs: &[&str],
        write: impl FnOnce(Protection) -> Result<T>,
    ) -> Result<T> {
        self.with_protection(|view, index| {
            let mut protection = Protection::Plain;
            for doc in docs {
                match view.decide(Some(&self.vault), index, doc, true) {
                    Protection::Sealed => return write(Protection::Sealed),
                    Protection::Pending => protection = Protection::Pending,
                    Protection::Plain => {}
                }
            }
            write(protection)
        })?
    }

    /// Writes a local document file using the same decision as its log records.
    pub(crate) fn write_document_file(
        &self,
        doc: &str,
        path: &Path,
        bytes: &[u8],
    ) -> Result<(Protection, bool)> {
        crate::vault::files::write_document(self, doc, path, bytes)
    }

    /// Prepares an update for publication under the same protection used for log writes.
    pub(crate) fn prepare_update(
        &self,
        doc: &str,
        kind: RecordKind,
        data: &[u8],
    ) -> Result<(String, Vec<u8>)> {
        match self.protection(doc, true)? {
            Protection::Plain => Ok((doc.to_owned(), data.to_vec())),
            Protection::Sealed => {
                let wire = format!("{}{doc}", crate::vault::SEALED_PREFIX);
                let sealed = self.vault.seal(doc, kind as u8, data)?;
                Ok((wire, sealed))
            }
            Protection::Pending => Err(Error::Locked),
        }
    }

    fn with_index<T>(&self, f: impl FnOnce(&Index) -> T) -> Result<T> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        if !index.built {
            self.refresh_locked(&mut index)?;
        }
        Ok(f(&index))
    }

    /// Reads the indexed frames for the query before using their contents or metadata.
    fn checked_records(
        &self,
        refresh: bool,
        select: impl Fn(&Index) -> Vec<Loc>,
    ) -> Result<CheckedRecords> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        if refresh || !index.built {
            self.refresh_locked(&mut index)?;
        }
        loop {
            let mut locs = select(&index);
            locs.sort_by(|a, b| {
                a.file
                    .parent()
                    .cmp(&b.file.parent())
                    .then_with(|| a.file_order().cmp(&b.file_order()))
            });
            let mut out = Vec::with_capacity(locs.len());
            let mut open: Option<(&Arc<PathBuf>, File, FileStamp)> = None;
            for loc in &locs {
                if open
                    .as_ref()
                    .is_none_or(|(path, _, _)| !Arc::ptr_eq(path, &loc.file))
                {
                    match File::open(loc.file.as_ref()) {
                        Ok(file) => {
                            let path = loc.file.as_ref();
                            let stamp = FileStamp::from_file(&file).at(path)?;
                            let known = &index.files[path].cursor;
                            let mut file = file;
                            if known.stamp != stamp
                                && known.append_prefix(&mut file, &stamp).at(path)?.is_none()
                            {
                                break;
                            }
                            open = Some((&loc.file, file, stamp));
                        }
                        Err(e) if e.kind() == std::io::ErrorKind::NotFound => break,
                        Err(e) => return Err(e).at(loc.file.as_ref()),
                    }
                }
                let Some((_, file, stamp)) = open.as_mut() else {
                    break;
                };
                let Some(data) = loc.read(file)? else {
                    break;
                };
                if *stamp != FileStamp::from_file(file).at(loc.file.as_ref())? {
                    break;
                }
                out.push(data);
            }
            if out.len() == locs.len() {
                return Ok((locs, out, index.sources.clone()));
            }
            // A damaged frame ends its file, including for other documents. A fresh scan
            // also drops any pack sources beyond that frame and finds replacement files.
            if let Some(loc) = locs.get(out.len()) {
                index.forget_file(&loc.file);
            }
            self.refresh_locked(&mut index)?;
            index.rebuild_sources(&self.all_files()?);
        }
    }

    fn checked_doc(&self, doc_id: &str, refresh: bool) -> Result<CheckedRecords> {
        self.checked_records(refresh, |index| {
            index.docs.get(doc_id).cloned().unwrap_or_default()
        })
    }

    /// Returns the data of all records for `doc_id` (updates, snapshots and
    /// packed states), from every device folder. Yrs updates commute, so the
    /// order does not change the result.
    ///
    /// Sealed records are opened. While the library is locked, reading an
    /// encrypted note fails with `Locked`; for a note that is no longer
    /// encrypted the sealed records are left out (the device that removed
    /// the encryption wrote its whole state in the clear).
    pub fn read_doc(&self, doc_id: &str) -> Result<Vec<Vec<u8>>> {
        self.read_doc_with_refresh(doc_id, true)
    }

    fn read_doc_with_refresh(&self, doc_id: &str, refresh: bool) -> Result<Vec<Vec<u8>>> {
        let unlocked = self.vault.is_unlocked();
        let records = self.checked_doc(doc_id, refresh)?;
        if !unlocked {
            let protection = self.protection(doc_id, true)?;
            // A standalone log without a vault can read the validated prefix of a damaged file.
            if protection != Protection::Plain
                && (protection == Protection::Sealed
                    || self.hooks().is_some()
                    || self.vault.is_set_up())
            {
                return Err(Error::Locked);
            }
        }
        self.decode_records(doc_id, records, unlocked)
    }

    /// The page identifiers in a notebook's verified records and incoming updates. When locked,
    /// its existing plain metadata can still establish membership without exposing the book.
    pub(crate) fn notebook_membership<'a>(
        &self,
        notebook: &crate::NotebookId,
        mut incoming: impl Iterator<Item = &'a [u8]>,
    ) -> Result<Vec<crate::PageId>> {
        use yrs::{Map, Transact, Update, updates::decoder::Decode};

        let doc_id = crate::doc::notebook::book_doc_id(notebook);
        let records = self.checked_doc(&doc_id, true)?;
        let prior = self.decode_records(&doc_id, records, self.vault.is_unlocked())?;
        let doc = crate::crdt::new_doc();
        let pages = doc.get_or_insert_map("pages");
        {
            let mut txn = doc.transact_mut();
            let mut apply = |bytes: &[u8]| -> Result<()> {
                let update = Update::decode_v1(bytes).map_err(|error| Error::Crdt {
                    doc: doc_id.clone(),
                    message: error.to_string(),
                })?;
                txn.apply_update(update).map_err(|error| Error::Crdt {
                    doc: doc_id.clone(),
                    message: error.to_string(),
                })
            };
            prior.iter().map(Vec::as_slice).try_for_each(&mut apply)?;
            incoming.try_for_each(apply)?;
        }
        let txn = doc.transact();
        Ok(pages
            .keys(&txn)
            .filter_map(|id| crate::PageId::parse(id).ok())
            .collect())
    }

    fn decode_records(
        &self,
        doc_id: &str,
        (locs, records, _): CheckedRecords,
        unlocked: bool,
    ) -> Result<Vec<Vec<u8>>> {
        let mut out = Vec::with_capacity(locs.len());
        for (loc, mut data) in locs.into_iter().zip(records) {
            if loc.kind == RecordKind::Sealed as u8 && !unlocked {
                continue;
            }
            let mut kind = loc.kind;
            if kind == RecordKind::Sealed as u8 {
                (kind, data) = self.vault.open(doc_id, &data)?;
            }
            if kind == RecordKind::Packed as u8 {
                data = zstd::bulk::decompress(&data, 1 << 30).map_err(|e| Error::Format {
                    path: loc.file.as_ref().clone(),
                    message: format!("damaged pack record: {e}"),
                })?;
            }
            out.push(data);
        }
        Ok(out)
    }

    /// Whether the stored marks and records still require sealing, independent of the manifest.
    pub(crate) fn stays_sealed(&self, doc_id: &str) -> Result<bool> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        Ok(self
            .protection_view(&index)?
            .sealing_unopened(doc_id, index.item_sealings(doc_id)))
    }

    /// Keys that can be removed from the notebook protection set after a proven opening.
    pub(crate) fn opened_notebook_keys(
        &self,
        candidates: &HashSet<String>,
    ) -> Result<HashSet<String>> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        let view = self.protection_view(&index)?;
        if !view.complete {
            return Ok(HashSet::new());
        }
        Ok(candidates
            .iter()
            .filter(|item| {
                let doc = if item.starts_with("b-") {
                    format!("book:{item}")
                } else {
                    format!("page:{item}")
                };
                let sealings = index.item_sealings(&doc);
                view.marks.opened.contains_key(item.as_str())
                    && !view.sealing_unopened(&doc, sealings)
                    && !view.has_new_sealing(&doc, sealings)
            })
            .cloned()
            .collect())
    }

    pub fn sealed_records(&self, doc_id: &str) -> Result<Vec<Vec<u8>>> {
        let (locs, records, _) = self.checked_doc(doc_id, true)?;
        Ok(locs
            .into_iter()
            .zip(records)
            .filter_map(|(loc, data)| (loc.kind == RecordKind::Sealed as u8).then_some(data))
            .collect())
    }

    /// True when this device's own log still has records of an encrypted
    /// note that are not sealed, or records of a plain note that are.
    pub fn needs_reseal(&self) -> Result<bool> {
        self.needs_reseal_except(&[])
    }

    pub(crate) fn needs_reseal_except(&self, pending: &[MigrationCandidate]) -> Result<bool> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        let view = self.protection_view(&index)?;
        let deferred = self.deferred_migration_docs(&index, &view, pending);
        let own = self.device_dir();
        Ok(index.docs.iter().any(|(doc, locs)| {
            if deferred.contains(doc) {
                return false;
            }
            let should_seal = match view.decide(Some(&self.vault), &index, doc, true) {
                Protection::Sealed => true,
                Protection::Plain => false,
                Protection::Pending => return false,
            };
            locs.iter().any(|loc| {
                loc.file.starts_with(&own) && (loc.kind == RecordKind::Sealed as u8) != should_seal
            })
        }))
    }

    /// Returns the first protected document that still has an unsealed content record
    /// in this device's active files (excluding deferred legacy migration candidates).
    pub(crate) fn unsealed_protected_doc(
        &self,
        pending: &[MigrationCandidate],
    ) -> Result<Option<String>> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        let view = self.protection_view(&index)?;
        let deferred = self.deferred_migration_docs(&index, &view, pending);
        let own = self.device_dir();
        let mut unsealed: Vec<String> = index
            .docs
            .iter()
            .filter_map(|(doc, locs)| {
                if deferred.contains(doc) {
                    return None;
                }
                if view.decide(Some(&self.vault), &index, doc, true) != Protection::Sealed {
                    return None;
                }
                locs.iter()
                    .any(|loc| loc.file.starts_with(&own) && loc.kind != RecordKind::Sealed as u8)
                    .then(|| doc.clone())
            })
            .collect();
        unsealed.sort();
        Ok(unsealed.into_iter().next())
    }

    /// Tests only: appends a plain record as a version before E5 would have (a plain edit of a decrypted note).
    #[cfg(test)]
    pub(crate) fn append_plain_for_test(&self, doc_id: &str, data: &[u8]) -> Result<()> {
        self.append_raw(RecordKind::Update, doc_id, data)
    }

    #[cfg(test)]
    pub(crate) fn newest_is_sealed_anywhere(&self, doc_id: &str) -> Result<bool> {
        self.refresh()?;
        self.with_index(|index| newest_is_sealed(index.docs.get(doc_id).into_iter().flatten()))
    }

    /// Selects the legacy eligibility and the opening's digests from the same validated file snapshot.
    pub(crate) fn migration_candidate(
        &self,
        primary: &str,
        items: &HashSet<&str>,
    ) -> Result<Option<MigrationCandidate>> {
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        let view = self.protection_view(&index)?;
        Ok(self.migration_candidate_in(&index, &view, primary, items))
    }

    fn migration_candidate_in(
        &self,
        index: &Index,
        view: &ProtectionView,
        primary: &str,
        items: &HashSet<&str>,
    ) -> Option<MigrationCandidate> {
        if !view.complete {
            return None;
        }
        let locs: Vec<_> = index
            .docs
            .iter()
            .filter(|(doc, _)| crate::vault::item_of(doc).is_some_and(|item| items.contains(item)))
            .flat_map(|(_, locs)| locs)
            .collect();
        let primary_locs = || {
            locs.iter()
                .copied()
                .filter(|loc| loc.doc.as_ref() == primary)
        };
        if !primary_locs().any(|loc| loc.kind == RecordKind::Sealed as u8)
            || newest_is_sealed(primary_locs())
            || locs.iter().any(|loc| self.vault.is_sealed(&loc.doc))
        {
            return None;
        }
        let mut digests: HashMap<String, HashSet<u64>> = items
            .iter()
            .map(|item| ((*item).to_owned(), HashSet::new()))
            .collect();
        let mut docs: Vec<String> = locs.iter().map(|loc| loc.doc.to_string()).collect();
        docs.sort_unstable();
        docs.dedup();
        for loc in locs
            .iter()
            .filter(|loc| loc.kind == RecordKind::Sealed as u8)
        {
            if let Some(all) =
                crate::vault::item_of(&loc.doc).and_then(|item| digests.get_mut(item))
            {
                all.insert(loc.digest);
                all.extend(originals_of(loc.digest, &view.sources));
            }
        }
        Some(MigrationCandidate {
            primary: primary.to_owned(),
            docs,
            digests,
        })
    }

    pub(crate) fn matches_migration_candidate(
        &self,
        candidate: &MigrationCandidate,
    ) -> Result<bool> {
        let items: HashSet<_> = candidate.digests.keys().map(String::as_str).collect();
        Ok(self
            .migration_candidate(&candidate.primary, &items)?
            .as_ref()
            == Some(candidate))
    }

    pub(crate) fn migration_pending(&self) -> Vec<MigrationCandidate> {
        self.migration_pending
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
    }

    pub(crate) fn set_migration_pending(&self, candidates: Vec<MigrationCandidate>) {
        *self
            .migration_pending
            .lock()
            .unwrap_or_else(|e| e.into_inner()) = candidates;
    }

    pub(crate) fn migration_still_pending(&self, candidate: &MigrationCandidate) -> Result<bool> {
        if candidate
            .digests
            .keys()
            .any(|item| crate::vault::marks::has_any_mark(self, item))
        {
            return Ok(false);
        }
        self.matches_migration_candidate(candidate)
    }

    fn deferred_migration_docs(
        &self,
        index: &Index,
        view: &ProtectionView,
        pending: &[MigrationCandidate],
    ) -> HashSet<String> {
        pending
            .iter()
            .filter(|candidate| {
                let items: HashSet<_> = candidate.digests.keys().map(String::as_str).collect();
                !items.iter().any(|item| {
                    view.marks.opened.contains_key(*item) || view.marks.sealed.contains(*item)
                }) && self
                    .migration_candidate_in(index, view, &candidate.primary, &items)
                    .as_ref()
                    == Some(*candidate)
            })
            .flat_map(|candidate| candidate.docs.iter().cloned())
            .collect()
    }

    /// Tests only: the folder that holds every device's log.
    #[cfg(test)]
    pub(crate) fn root_for_test(&self) -> &Path {
        &self.root
    }

    /// E5: the digests of every sealed record, on any device, of the documents of `item` (a note's, a notebook's book
    /// or a page's), for an opening to record what it saw.
    pub(crate) fn sealed_digests_for_item(&self, item: &str) -> Result<HashSet<u64>> {
        let (locs, _, sources) = self.checked_records(true, |index| {
            index
                .docs
                .iter()
                .filter(|(doc, _)| crate::vault::item_of(doc) == Some(item))
                .flat_map(|(_, locs)| locs.iter().cloned())
                .collect()
        })?;
        let sources = with_synced_packs(&sources, &crate::vault::marks::pack_sources(self));
        Ok(locs
            .iter()
            .filter(|l| l.kind == RecordKind::Sealed as u8)
            .flat_map(|l| {
                let mut all = originals_of(l.digest, &sources);
                all.push(l.digest);
                all
            })
            .collect())
    }

    /// True when the log has at least one record for `doc_id`.
    pub fn has_doc(&self, doc_id: &str) -> Result<bool> {
        Ok(!self.checked_doc(doc_id, true)?.0.is_empty())
    }

    /// The ids of all documents that have at least one record.
    pub fn doc_ids(&self) -> Result<HashSet<String>> {
        self.refresh()?;
        self.with_index(|i| i.docs.keys().cloned().collect())
    }

    /// Number of records stored for each document.
    pub fn record_counts(&self) -> Result<HashMap<String, usize>> {
        self.refresh()?;
        self.with_index(|i| i.docs.iter().map(|(k, v)| (k.clone(), v.len())).collect())
    }

    fn all_files(&self) -> Result<Vec<PathBuf>> {
        let entries = match fs::read_dir(&self.root) {
            Ok(entries) => entries,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
            Err(e) => return Err(e).at(&self.root),
        };
        let mut dirs = Vec::new();
        for entry in entries {
            let entry = entry.at(&self.root)?;
            if entry
                .file_name()
                .to_str()
                .is_some_and(|name| DeviceId::parse(name).is_ok())
                && entry.file_type().at(entry.path())?.is_dir()
            {
                dirs.push(entry.path());
            }
        }
        dirs.sort();
        let mut out = Vec::new();
        for dir in dirs {
            out.extend(packs(&dir)?.into_iter().map(|(_, p)| p));
            out.extend(segments(&dir)?.into_iter().map(|(_, p)| p));
        }
        Ok(out)
    }

    /// Records that other devices wrote to their folders since the last
    /// call, for a library in a cloud folder whose provider brings them.
    /// `seen` holds the validated generation and last frame boundary of each peer file. A new generation is
    /// read from its header. Packed and sealed records come as stored. The read index is refreshed separately.
    pub fn read_others(&self, seen: &mut HashMap<String, FileCursor>) -> Result<Vec<SharedRecord>> {
        let own = self.device_dir();
        let mut out = Vec::new();
        let mut present = HashSet::new();
        for path in self.all_files()? {
            if path.starts_with(&own) {
                continue;
            }
            let Ok(rel) = path.strip_prefix(&self.root) else {
                continue;
            };
            let rel = rel.to_string_lossy().replace('\\', "/");
            present.insert(rel.clone());
            let Ok(mut file) = File::open(&path) else {
                continue;
            };
            let Ok(Some(scan)) = scan_file(&mut file, &path, seen.get(&rel)) else {
                continue;
            };
            for (_, r) in scan.records {
                if is_content(r.kind) {
                    out.push(SharedRecord {
                        kind: r.kind,
                        doc_id: r.doc_id,
                        data: r.data,
                    });
                }
            }
            seen.insert(rel, scan.cursor);
        }
        seen.retain(|k, _| present.contains(k));
        Ok(out)
    }

    /// Reconstructs the note state before the current cloud-folder batch. Local records are already known.
    /// A peer's prefix must still match the cursor from the last successful ingest. When a provider replaced
    /// that prefix, its old bytes are unavailable, so skip line repair for this batch.
    pub(crate) fn ingested_note_updates(
        &self,
        seen: &HashMap<String, FileCursor>,
        docs: &HashSet<&str>,
    ) -> Result<HashMap<String, Vec<Vec<u8>>>> {
        let mut updates: HashMap<String, Vec<Vec<u8>>> = HashMap::new();
        if docs.is_empty() {
            return Ok(updates);
        }
        let own = self.device_dir();
        let mut records = Vec::new();
        let mut validated = 0;
        let relevant =
            |record: &Record| is_content(record.kind) && docs.contains(record.doc_id.as_str());
        for path in self.all_files()? {
            if path.starts_with(&own) {
                let mut file = File::open(&path).at(&path)?;
                if let Some(scan) = scan_file(&mut file, &path, None)? {
                    records.extend(
                        scan.records
                            .into_iter()
                            .map(|(_, record)| record)
                            .filter(relevant),
                    );
                }
                continue;
            }
            let Ok(rel) = path.strip_prefix(&self.root) else {
                continue;
            };
            let rel = rel.to_string_lossy().replace('\\', "/");
            let Some(cursor) = seen.get(&rel).filter(|cursor| cursor.done != 0) else {
                continue;
            };
            let Ok(file) = File::open(&path) else {
                return Ok(HashMap::new());
            };
            let mut bytes = Vec::new();
            file.take(cursor.done).read_to_end(&mut bytes).at(&path)?;
            if bytes.len() as u64 != cursor.done || *blake3::hash(&bytes).as_bytes() != cursor.hash
            {
                return Ok(HashMap::new());
            }
            records.extend(parse_segment(&bytes, &path)?.0.into_iter().filter(relevant));
            validated += 1;
        }
        if validated != seen.values().filter(|cursor| cursor.done != 0).count() {
            return Ok(HashMap::new());
        }
        for record in records {
            let record = SharedRecord {
                kind: record.kind,
                doc_id: record.doc_id,
                data: record.data,
            };
            match self.open_shared(&record) {
                Ok(data) => updates.entry(record.doc_id).or_default().push(data),
                // No line repair on a baseline that could not be read in full.
                Err(Error::Locked) => return Ok(HashMap::new()),
                Err(error) => return Err(error),
            }
        }
        for doc in docs {
            updates.entry((*doc).to_owned()).or_default();
        }
        Ok(updates)
    }

    /// Turns a record from [`CrdtLog::read_others`] into a Yrs update:
    /// unpacked and, when sealed, opened (`Locked` while locked).
    pub fn open_shared(&self, record: &SharedRecord) -> Result<Vec<u8>> {
        let (mut kind, mut data) = (record.kind, record.data.clone());
        if kind == RecordKind::Sealed as u8 {
            (kind, data) = self.vault.open(&record.doc_id, &data)?;
        }
        if kind == RecordKind::Packed as u8 {
            data = zstd::bulk::decompress(&data, 1 << 30).map_err(|e| Error::Format {
                path: self.root.clone(),
                message: format!("damaged pack record: {e}"),
            })?;
        }
        Ok(data)
    }

    /// True when another device's folder has a file that is not on this
    /// device yet (a cloud provider's stand-in, such as iCloud's
    /// `.seg-000001.log.icloud`).
    pub fn others_pending(&self) -> bool {
        let own = self.device.as_str();
        let Ok(dirs) = fs::read_dir(&self.root) else {
            return false;
        };
        dirs.filter_map(|d| d.ok())
            .filter(|d| d.file_name().to_str() != Some(own))
            .filter_map(|d| fs::read_dir(d.path()).ok())
            .flat_map(|files| files.filter_map(|f| f.ok()))
            .any(|f| {
                f.file_name()
                    .to_str()
                    .is_some_and(crate::cloudfolder::is_placeholder_name)
            })
    }

    /// The size of the log.
    pub fn stats(&self) -> Result<LogStats> {
        let mut stats = LogStats::default();
        let own = self.device_dir();
        for path in self.all_files()? {
            let len = fs::metadata(&path).map(|m| m.len()).unwrap_or(0);
            stats.total_bytes += len;
            if path.parent() == Some(own.as_path()) {
                let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("");
                if pack_number(name).is_some() {
                    stats.own_pack_bytes += len;
                } else {
                    stats.own_segment_bytes += len;
                }
            }
        }
        let own_files: Vec<PathBuf> = segments(&own)?.into_iter().map(|(_, p)| p).collect();
        stats.own_records = self.with_index(|i| {
            i.docs
                .values()
                .flatten()
                .filter(|l| own_files.iter().any(|f| f == l.file.as_ref()))
                .count() as u64
        })?;
        Ok(stats)
    }

    /// Compacts this device's folder (SYN-03): the records of each document
    /// in this device's segments and packs are merged into one, written as a
    /// new pack, and the old segments and packs are deleted. Documents in
    /// `drop` (permanently deleted items) are left out. Other devices'
    /// folders are never touched. Returns the number of documents packed.
    pub fn compact(&self, drop: &HashSet<String>) -> Result<usize> {
        self.compact_and_record(drop, false)
    }

    /// Compacts even a log that is one pack already, so the records of
    /// notes encrypted or decrypted since are sealed or opened.
    pub fn reseal(&self, drop: &HashSet<String>) -> Result<usize> {
        self.compact_and_record(drop, true)
    }

    /// Records what each new sealed pack covers in the marks after releasing the log writer.
    fn compact_and_record(&self, drop: &HashSet<String>, force: bool) -> Result<usize> {
        // Best effort, before and after: a pack whose sources didn't make it into the marks yet is recorded before a
        // compaction replaces it, and the new ones after. A failure is tried again at the next compaction or unlock.
        let _ = crate::vault::marks::reconcile_packs(self);
        let mut packed = 0;
        for _ in 0..MAX_COMPACT_ATTEMPTS {
            match self.compact_with(drop, force)? {
                CompactOutcome::Idle => break,
                CompactOutcome::Retry => continue,
                CompactOutcome::Packed(count) => {
                    packed = count;
                    break;
                }
            }
        }
        let _ = crate::vault::marks::reconcile_packs(self);
        if force {
            let pending = self.migration_pending();
            if let Some(doc) = self.unsealed_protected_doc(&pending)? {
                if !self.vault.is_unlocked() {
                    return Err(Error::Locked);
                }
                return Err(Error::Crdt {
                    doc,
                    message: "protected plaintext records could not be resealed".into(),
                });
            }
        }
        Ok(packed)
    }

    /// E5: every sealed pack in the index with a `Sources` record here, as (document, pack digest, originals).
    #[allow(clippy::type_complexity)]
    pub(crate) fn local_pack_sources(&self) -> Result<Vec<(String, u64, Vec<u64>)>> {
        self.refresh()?;
        self.with_index(|i| {
            let mut out = Vec::new();
            for (doc, locs) in &i.docs {
                for l in locs.iter().filter(|l| l.kind == RecordKind::Sealed as u8) {
                    if let Some(originals) = i.sources.get(&l.digest) {
                        out.push((doc.clone(), l.digest, originals.clone()));
                    }
                }
            }
            out
        })
    }

    fn compact_with(&self, drop: &HashSet<String>, force: bool) -> Result<CompactOutcome> {
        // Hold the writer so nothing is appended meanwhile.
        let mut writer = self.writer.lock().unwrap_or_else(|e| e.into_inner());
        *writer = None;
        let dir = self.device_dir();
        let old_segments = segments(&dir)?;
        let old_packs = packs(&dir)?;
        if old_segments.is_empty() && old_packs.len() <= 1 && !force {
            return Ok(CompactOutcome::Idle);
        }
        let mut docs: HashMap<String, Vec<Vec<u8>>> = HashMap::new();
        // Sealed records are opened and merged while unlocked, so the
        // records of an encrypted note end up sealed and those of a plain
        // note in the clear. Locked, they stay as they are.
        let unlocked = self.vault.is_unlocked();
        self.refresh()?;
        let pending = self.migration_pending();
        #[cfg(test)]
        {
            let mut deliveries = COMPACTION_DELIVERIES.lock().unwrap();
            if let Some(i) = deliveries
                .iter()
                .position(|delivery| delivery.root == self.root)
            {
                let delivery = deliveries.remove(i);
                let peer = Self::new(
                    self.root.clone(),
                    DeviceId::parse("d-late-compaction").unwrap(),
                );
                peer.append_sealed(&delivery.doc, &delivery.sealed)?;
            }
        }
        let (generation, view, deferred, decisions, frozen_files) = {
            let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
            self.refresh_locked(&mut index)?;
            let view = self.protection_view(&index)?;
            // Retention is decided from the same refreshed records as the pack. An obsolete candidate
            // cannot preserve plaintext at its old offset when a peer sealing has arrived.
            let deferred = self.deferred_migration_docs(&index, &view, &pending);
            let mut decisions = HashMap::new();
            let mut frozen_files = HashSet::new();
            for (doc, locs) in &index.docs {
                let protection = view.decide(Some(&self.vault), &index, doc, true);
                decisions.insert(doc.clone(), protection);
                if protection == Protection::Pending
                    || (!unlocked && protection == Protection::Sealed)
                {
                    for loc in locs.iter().filter(|loc| {
                        loc.kind != RecordKind::Sealed as u8
                            && loc.file.starts_with(&dir)
                            && !drop.contains(doc)
                    }) {
                        // Leave the entire file untouched until these records can be sealed.
                        frozen_files.insert(loc.file.as_ref().clone());
                    }
                }
            }
            (index.generation, view, deferred, decisions, frozen_files)
        };
        let mut originals: HashMap<String, HashSet<u64>> = HashMap::new();
        let mut kept: Vec<(String, Vec<u8>)> = Vec::new();
        let mut retained_files = HashMap::new();
        for (_, path) in old_packs.iter().chain(&old_segments) {
            if frozen_files.contains(path) {
                continue;
            }
            let mut bytes = fs::read(path).at(path)?;
            let (records, _) = parse_located(&bytes, path, HEADER_LEN)?;
            let keep = |record: &Record| {
                deferred.contains(&record.doc_id) && !drop.contains(&record.doc_id)
            };
            let retain_to = if deferred.is_empty() {
                0
            } else {
                records
                    .iter()
                    .rfind(|(_, record)| keep(record))
                    .map_or(0, |(offset, record)| {
                        *offset as usize + FRAME_OVERHEAD + record.doc_id.len() + record.data.len()
                    })
            };
            for (offset, r) in records {
                if keep(&r) {
                    continue;
                }
                let offset = offset as usize;
                let frame_end = offset + FRAME_OVERHEAD + r.doc_id.len() + r.data.len();
                if frame_end < retain_to {
                    let should_seal = decisions.get(&r.doc_id) == Some(&Protection::Sealed);
                    if !drop.contains(&r.doc_id)
                        && (!is_content(r.kind)
                            || (r.kind == RecordKind::Sealed as u8) == should_seal)
                    {
                        // A record already in the right form can stay in the retained prefix.
                        continue;
                    }
                    // Retained frames stay at their original offsets. Checkpoints replace older
                    // frames that moved to the new pack or were dropped.
                    let payload = &mut bytes[offset + 4..frame_end - 4];
                    payload.fill(0);
                    payload[0] = RecordKind::Checkpoint as u8;
                    let crc = crc32c(payload).to_le_bytes();
                    bytes[frame_end - 4..frame_end].copy_from_slice(&crc);
                }
                if drop.contains(&r.doc_id) || !is_content(r.kind) {
                    continue;
                }
                let (kind, data) = if r.kind == RecordKind::Sealed as u8 {
                    if !unlocked {
                        // Kept as it is until an unlocked compaction.
                        kept.push((r.doc_id, r.data));
                        continue;
                    }
                    let digest = record_digest(r.kind, &r.data);
                    originals
                        .entry(r.doc_id.clone())
                        .or_default()
                        .extend(originals_of(digest, &view.sources));
                    self.vault.open(&r.doc_id, &r.data)?
                } else {
                    (r.kind, r.data)
                };
                let data = if kind == RecordKind::Packed as u8 {
                    zstd::bulk::decompress(&data, 1 << 30).map_err(|e| Error::Format {
                        path: path.clone(),
                        message: format!("damaged pack record: {e}"),
                    })?
                } else {
                    data
                };
                docs.entry(r.doc_id).or_default().push(data);
            }
            if retain_to != 0 {
                bytes.truncate(retain_to);
                retained_files.insert(path.clone(), bytes);
            }
        }
        let next = old_packs.last().map_or(1, |(n, _)| n + 1);
        let path = dir.join(pack_name(next));
        let mut out = PACK_MAGIC.to_vec();
        out.extend_from_slice(&LOG_VERSION.to_le_bytes());
        let mut ids: Vec<&String> = docs.keys().collect();
        ids.sort();
        for id in &ids {
            let updates = &docs[*id];
            let merged = if updates.len() == 1 {
                updates[0].clone()
            } else {
                yrs::merge_updates_v1(updates).map_err(|e| Error::Crdt {
                    doc: (*id).clone(),
                    message: format!("cannot merge updates: {e}"),
                })?
            };
            let packed = zstd::bulk::compress(&merged, 3).map_err(|e| Error::Io {
                path: path.clone(),
                source: e,
            })?;
            let Some(protection) = decisions.get(*id) else {
                // A file changed after the protection view was captured.
                return Ok(CompactOutcome::Retry);
            };
            if *protection == Protection::Pending {
                return Ok(CompactOutcome::Retry);
            }
            if *protection == Protection::Sealed {
                let sealed = self.vault.seal(id, RecordKind::Packed as u8, &packed)?;
                out.extend_from_slice(&encode_record(RecordKind::Sealed, id, &sealed)?);
                // E5: which original sealed records the new pack covers, flattened, so an opening that saw them
                // still proves it. A pack with none listed is one no opening saw.
                if let Some(list) = originals.get(*id).filter(|l| !l.is_empty()) {
                    let mut list: Vec<u64> = list.iter().copied().collect();
                    list.sort_unstable();
                    let pack = record_digest(RecordKind::Sealed as u8, &sealed);
                    let data = encode_sources(pack, &list);
                    out.extend_from_slice(&encode_record(RecordKind::Sources, id, &data)?);
                }
            } else {
                out.extend_from_slice(&encode_record(RecordKind::Packed, id, &packed)?);
            }
        }
        for (id, sealed) in &kept {
            out.extend_from_slice(&encode_record(RecordKind::Sealed, id, sealed)?);
        }
        #[cfg(test)]
        {
            let delivery = {
                let mut deliveries = MID_COMPACTION_DELIVERIES
                    .lock()
                    .unwrap_or_else(|e| e.into_inner());
                deliveries
                    .iter()
                    .position(|delivery| delivery.root == self.root)
                    .map(|i| deliveries.remove(i))
            };
            if let Some(delivery) = delivery {
                let peer = Self::new(self.root.clone(), DeviceId::parse(&delivery.peer).unwrap());
                if let Some(sealed) = delivery.sealed {
                    peer.append_sealed(&delivery.doc, &sealed)?;
                }
                if let Some(plain) = delivery.plain {
                    peer.append_raw(RecordKind::Update, &delivery.doc, &plain)?;
                }
            }
        }
        let mut index = self.index.lock().unwrap_or_else(|e| e.into_inner());
        self.refresh_locked(&mut index)?;
        if index.generation != generation {
            // The input changed while we built the pack. Leave the original files for the next pass.
            return Ok(CompactOutcome::Retry);
        }
        for (doc, protection) in &decisions {
            if view.decide(Some(&self.vault), &index, doc, true) != *protection {
                return Ok(CompactOutcome::Retry);
            }
        }
        if out.len() as u64 > HEADER_LEN {
            crate::util::write_atomic(&path, &out)?;
        }
        for (_, p) in old_segments.iter().chain(&old_packs) {
            if frozen_files.contains(p) {
                continue;
            }
            if let Some(bytes) = retained_files.remove(p) {
                crate::util::write_atomic(p, &bytes)?;
                continue;
            }
            match fs::remove_file(p) {
                Ok(()) => {}
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
                Err(e) => return Err(e).at(p),
            }
        }
        *index = Index::default();
        Ok(CompactOutcome::Packed(ids.len()))
    }
}

/// Newest follows file and frame order within each device, regardless of delivery order.
fn newest_is_sealed<'a>(locs: impl Iterator<Item = &'a Loc>) -> bool {
    let mut newest: HashMap<Option<&Path>, &Loc> = HashMap::new();
    for loc in locs {
        let newest = newest.entry(loc.file.parent()).or_insert(loc);
        if loc.file_order() > newest.file_order() {
            *newest = loc;
        }
    }
    newest
        .values()
        .any(|loc| loc.kind == RecordKind::Sealed as u8)
}

/// E5: whether the marks prove that `doc_id`'s item was deliberately decrypted since its last sealing. One place
/// decides: an opening that saw every sealing mark records the digest of every sealed record it saw (`opened`, per
/// item), and every sealed record of the document now must be one of those. A sealed record no opening saw wins,
/// from any device and also from an app before E5 that seals without a mark. Digests don't depend on order, so a
/// rebuilt index decides the same.
///
/// A sealed pack made by a compaction counts as seen when every original sealed record it lists (`sources`) was seen;
/// one that merged in an unseen sealing, or whose list can't be read, counts as unseen.
fn proven(
    doc_id: &str,
    opened: &HashMap<String, HashSet<u64>>,
    locs: &[Loc],
    sources: &HashMap<u64, Vec<u64>>,
) -> bool {
    let Some(seen) = crate::vault::item_of(doc_id).and_then(|item| opened.get(item)) else {
        return false;
    };
    locs.iter()
        .filter(|l| l.kind == RecordKind::Sealed as u8)
        .all(|l| proves_digest(seen, l.digest, sources))
}

fn proves_digest(seen: &HashSet<u64>, digest: u64, sources: &HashMap<u64, Vec<u64>>) -> bool {
    seen.contains(&digest)
        || sources.get(&digest).is_some_and(|originals| {
            !originals.is_empty() && originals.iter().all(|original| seen.contains(original))
        })
}

/// E5: the packs this device read from `Sources` records, with those other devices made known in the synced marks.
fn with_synced_packs(
    local: &HashMap<u64, Vec<u64>>,
    synced: &HashMap<u64, Vec<u64>>,
) -> HashMap<u64, Vec<u64>> {
    let mut all = synced.clone();
    all.extend(local.iter().map(|(k, v)| (*k, v.clone())));
    all
}

/// E5: the original sealed records `digest` stands for: a pack's listed originals, or itself.
fn originals_of(digest: u64, sources: &HashMap<u64, Vec<u64>>) -> Vec<u64> {
    sources
        .get(&digest)
        .cloned()
        .unwrap_or_else(|| vec![digest])
}

/// What [`CrdtLog::seal_locked_updates`] did: how many kept updates went into the log, and how many stay.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct LockedUpdates {
    pub sealed: usize,
    pub kept: usize,
}

/// The folder, inside this device's log folder, of updates kept while locked (E5).
const LOCKED_DIR: &str = "locked-updates";

/// Makes the kept files' names unique within a millisecond.
static LOCKED_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

#[cfg(test)]
mod tests {
    use super::*;

    /// The digests of `doc_id`'s sealed records in `log`'s index.
    fn sealed_digests(log: &CrdtLog, doc_id: &str) -> HashSet<u64> {
        log.with_index(|i| {
            i.docs[doc_id]
                .iter()
                .filter(|l| l.kind == RecordKind::Sealed as u8)
                .map(|l| l.digest)
                .collect()
        })
        .unwrap()
    }

    /// Whether `log` counts `doc_id` (item `i-x`) as proven, with an opening that saw `seen`.
    fn proven_with(log: &CrdtLog, doc_id: &str, seen: &HashSet<u64>) -> bool {
        let opened = HashMap::from([("i-x".to_owned(), seen.clone())]);
        log.with_index(|i| proven(doc_id, &opened, &i.docs[doc_id], &i.sources))
            .unwrap()
    }

    /// E5 (the opening's record of what it saw): A seals, B decrypts on purpose (its opening saw A's sealed record), and
    /// it's proven, also from A's side and after the index is built again; a later sealing on C (an app before E5, no
    /// mark) is one the opening never saw, so the item is sealed.
    /// E5 (packs): a pack whose `Sources` list can't be read, or lists an original no opening saw, is unseen.
    #[test]
    fn a_pack_counts_only_through_a_readable_list_of_seen_originals() {
        let seen = HashSet::from([1u64, 2]);
        let opened = HashMap::from([("i-x".to_owned(), seen)]);
        let pack = Loc {
            file: Arc::new(PathBuf::from("d-a/pack-1")),
            offset: 0,
            len: 1,
            kind: RecordKind::Sealed as u8,
            doc: Arc::from("md:i-x"),
            data_hash: blake3::hash(b""),
            digest: 99,
        };
        let locs = vec![pack];
        let listed = HashMap::from([(99u64, vec![1u64, 2])]);
        assert!(proven("md:i-x", &opened, &locs, &listed));
        let with_unseen = HashMap::from([(99u64, vec![1u64, 3])]);
        assert!(!proven("md:i-x", &opened, &locs, &with_unseen));
        assert!(!proven("md:i-x", &opened, &locs, &HashMap::new()));
        // A damaged list doesn't decode, so there's none.
        assert!(decode_sources(&[1, 2, 3]).is_none());
        assert_eq!(
            decode_sources(&encode_sources(99, &[1, 2])),
            Some((99, vec![1, 2]))
        );
    }

    #[test]
    fn an_opening_proves_what_it_saw_and_no_later_sealing() {
        let dir = tempfile::tempdir().unwrap();
        let a = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        let b = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-b").unwrap());
        let c = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-c").unwrap());
        a.append_sealed("md:i-x", b"sealed by A").unwrap();
        b.refresh().unwrap();
        let seen = sealed_digests(&b, "md:i-x");
        // E5's unproven-document write guard (760db450c) refuses a plain append until B saves its opening.
        assert!(matches!(
            b.append(RecordKind::Update, "md:i-x", b"plain before B's opening"),
            Err(Error::Locked)
        ));
        crate::vault::marks::mark_opened(&b, &["i-x"]).unwrap();
        b.append(RecordKind::Update, "md:i-x", b"plain after B's decryption")
            .unwrap();
        // Proven on B, and on A, though A's newest record there is still the sealed one.
        assert!(proven_with(&b, "md:i-x", &seen));
        a.refresh().unwrap();
        assert!(proven_with(&a, "md:i-x", &seen));
        // A rebuilt index decides the same.
        let fresh = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        assert!(proven_with(&fresh, "md:i-x", &seen));
        // C seals later, without a mark: not proven anywhere.
        c.append_sealed("md:i-x", b"sealed later by C").unwrap();
        let fresh = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-b").unwrap());
        assert!(!proven_with(&fresh, "md:i-x", &seen));
        assert!(fresh.stays_sealed("md:i-x").unwrap());
        // No opening at all: never proven.
        assert!(!proven_with(&fresh, "md:i-x", &HashSet::new()));
    }

    #[test]
    fn crc32c_check_value() {
        assert_eq!(crc32c(b"123456789"), 0xE306_9283);
        assert_eq!(crc32c(b""), 0);
    }

    #[test]
    fn append_and_read_back() {
        let dir = tempfile::tempdir().unwrap();
        let a = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        let b = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-b").unwrap());
        a.append(RecordKind::Update, "page:p-1", b"one").unwrap();
        b.append(RecordKind::Update, "page:p-1", b"two").unwrap();
        a.append(RecordKind::Update, "page:p-2", b"other").unwrap();
        a.append(RecordKind::Checkpoint, "page:p-1", b"marker")
            .unwrap();
        assert_eq!(
            a.read_doc("page:p-1").unwrap(),
            vec![b"one".to_vec(), b"two".to_vec()]
        );
        assert_eq!(b.read_doc("page:p-2").unwrap(), vec![b"other".to_vec()]);
        assert!(a.read_doc("page:p-3").unwrap().is_empty());
    }

    /// Two appends at once index each record once. The index used to be updated after the
    /// writer was let go, so the second append could read the first one's record from the file
    /// into the index, and the first then added it again: read back twice. The race needs the
    /// timing, so the old code did not fail every run.
    #[test]
    fn concurrent_appends_index_each_record_once() {
        let dir = tempfile::tempdir().unwrap();
        let log = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        log.append(RecordKind::Update, "t0", b"start").unwrap();
        // Builds the index, so the appends below update it.
        assert_eq!(log.read_doc("t0").unwrap(), vec![b"start".to_vec()]);
        const EACH: usize = 300;
        std::thread::scope(|scope| {
            for t in 0..2 {
                let log = &log;
                scope.spawn(move || {
                    for i in 0..EACH {
                        log.append(
                            RecordKind::Update,
                            &format!("t{t}"),
                            format!("{t}-{i}").as_bytes(),
                        )
                        .unwrap();
                    }
                });
            }
        });
        let mut first = vec![b"start".to_vec()];
        first.extend((0..EACH).map(|i| format!("0-{i}").into_bytes()));
        assert_eq!(log.read_doc("t0").unwrap(), first);
        let second: Vec<Vec<u8>> = (0..EACH).map(|i| format!("1-{i}").into_bytes()).collect();
        assert_eq!(log.read_doc("t1").unwrap(), second);
        // And a fresh index from the files agrees.
        let again = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        assert_eq!(again.read_doc("t1").unwrap(), second);
    }

    #[test]
    fn torn_tail_is_ignored_and_truncated() {
        let dir = tempfile::tempdir().unwrap();
        let device = DeviceId::parse("d-a").unwrap();
        let log = CrdtLog::new(dir.path().to_owned(), device.clone());
        log.append(RecordKind::Update, "doc", b"kept").unwrap();
        let seg = dir.path().join("d-a").join("seg-000001.log");
        let mut bytes = fs::read(&seg).unwrap();
        let valid = bytes.len();
        bytes.extend_from_slice(&[200, 0, 0, 0, 1, 2, 3]);
        fs::write(&seg, &bytes).unwrap();

        let log = CrdtLog::new(dir.path().to_owned(), device);
        assert_eq!(log.read_doc("doc").unwrap(), vec![b"kept".to_vec()]);
        log.append(RecordKind::Update, "doc", b"next").unwrap();
        assert_eq!(
            log.read_doc("doc").unwrap(),
            vec![b"kept".to_vec(), b"next".to_vec()]
        );
        assert!(fs::read(&seg).unwrap().len() > valid);
    }

    #[test]
    fn a_damaged_sealed_frame_ends_only_its_own_file() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().to_owned();
        let a = DeviceId::parse("d-a").unwrap();
        let log = CrdtLog::new(root.clone(), a.clone());
        let peer = CrdtLog::new(root.clone(), DeviceId::parse("d-b").unwrap());
        let doc = "md:i-x";
        #[allow(deprecated)]
        let identity = age::x25519::Identity::generate();
        log.vault().unlock(identity).unwrap();
        log.append(RecordKind::Update, doc, b"before").unwrap();
        peer.append(RecordKind::Update, doc, b"peer").unwrap();
        let seg = root.join("d-a").join(segment_name(1));
        let frame_start = fs::metadata(&seg).unwrap().len() as usize;
        let sealed = log
            .vault()
            .seal(doc, RecordKind::Update as u8, b"sealed")
            .unwrap();
        log.append_sealed(doc, &sealed).unwrap();
        log.append_raw(RecordKind::Update, doc, b"past the damage")
            .unwrap();
        log.append(
            RecordKind::Update,
            "md:i-y",
            b"past the damage in another document",
        )
        .unwrap();
        log.refresh().unwrap();
        let digests_first = CrdtLog::new(root.clone(), a.clone());
        assert!(log.stays_sealed(doc).unwrap());
        let expected = HashSet::from([record_digest(RecordKind::Sealed as u8, &sealed)]);
        assert_eq!(
            digests_first.sealed_digests_for_item("i-x").unwrap(),
            expected
        );
        assert_eq!(log.sealed_records(doc).unwrap(), vec![sealed]);

        let mut bytes = fs::read(&seg).unwrap();
        bytes[frame_start + 4 + 3 + doc.len()] ^= 0xff;
        fs::write(&seg, &bytes).unwrap();

        let fresh = CrdtLog::new(root, a);
        assert!(!log.stays_sealed(doc).unwrap());
        assert_eq!(
            log.stays_sealed(doc).unwrap(),
            fresh.stays_sealed(doc).unwrap()
        );
        assert!(
            digests_first
                .sealed_digests_for_item("i-x")
                .unwrap()
                .is_empty()
        );
        assert_eq!(
            digests_first.sealed_digests_for_item("i-x").unwrap(),
            fresh.sealed_digests_for_item("i-x").unwrap()
        );
        assert!(log.sealed_records(doc).unwrap().is_empty());
        assert_eq!(
            log.read_doc(doc).unwrap(),
            vec![b"before".to_vec(), b"peer".to_vec()]
        );
        assert_eq!(log.read_doc(doc).unwrap(), fresh.read_doc(doc).unwrap());
        assert!(!log.has_doc("md:i-y").unwrap());
    }

    fn segment_bytes(records: &[(&str, &[u8])]) -> Vec<u8> {
        let mut bytes = MAGIC.to_vec();
        bytes.extend_from_slice(&LOG_VERSION.to_le_bytes());
        for (doc, data) in records {
            bytes.extend_from_slice(&encode_record(RecordKind::Update, doc, data).unwrap());
        }
        bytes
    }

    #[test]
    fn a_late_older_pack_does_not_override_a_newer_segment() {
        let root = tempfile::tempdir().unwrap();
        let peer = CrdtLog::new(root.path().to_owned(), DeviceId::parse("d-peer").unwrap());
        let reader = CrdtLog::new(root.path().to_owned(), DeviceId::parse("d-reader").unwrap());
        let doc = "md:legacy";
        peer.append_raw(RecordKind::Update, doc, b"newer plain edit")
            .unwrap();
        reader.refresh().unwrap();
        assert!(!reader.newest_is_sealed_anywhere(doc).unwrap());
        let mut pack = PACK_MAGIC.to_vec();
        pack.extend_from_slice(&LOG_VERSION.to_le_bytes());
        pack.extend_from_slice(
            &encode_record(RecordKind::Sealed, doc, b"older sealed edit").unwrap(),
        );
        fs::write(peer.device_dir().join(pack_name(1)), pack).unwrap();
        reader.refresh().unwrap();
        assert!(reader.stays_sealed(doc).unwrap());
        let fresh = CrdtLog::new(root.path().to_owned(), reader.device().clone());
        fresh.refresh().unwrap();
        assert!(!fresh.newest_is_sealed_anywhere(doc).unwrap());
        assert!(!reader.newest_is_sealed_anywhere(doc).unwrap());
    }

    #[test]
    fn a_larger_replacement_is_read_from_its_header() {
        let dir = tempfile::tempdir().unwrap();
        let peer = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-peer").unwrap());
        let reader = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-reader").unwrap());
        peer.append(RecordKind::Update, "old", b"one").unwrap();
        let path = dir.path().join("d-peer").join(segment_name(1));
        let mut seen = Default::default();
        assert_eq!(reader.read_others(&mut seen).unwrap().len(), 1);
        assert_eq!(reader.read_doc("old").unwrap(), vec![b"one".to_vec()]);

        crate::util::write_atomic(
            &path,
            &segment_bytes(&[("new", b"two"), ("tail", b"three")]),
        )
        .unwrap();
        assert_eq!(reader.read_doc("new").unwrap(), vec![b"two".to_vec()]);
        assert!(reader.read_doc("old").unwrap().is_empty());
        let records = reader.read_others(&mut seen).unwrap();
        assert_eq!(
            records
                .iter()
                .map(|record| record.doc_id.as_str())
                .collect::<Vec<_>>(),
            vec!["new", "tail"]
        );
        assert!(reader.read_others(&mut seen).unwrap().is_empty());
    }

    #[test]
    fn warm_enumeration_lists_the_replacement_documents() {
        let dir = tempfile::tempdir().unwrap();
        let peer = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-peer").unwrap());
        let reader = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-reader").unwrap());
        let other_reader = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-other").unwrap());
        peer.append(RecordKind::Update, "old", b"one").unwrap();
        assert_eq!(reader.doc_ids().unwrap(), HashSet::from(["old".to_owned()]));
        assert_eq!(
            other_reader.record_counts().unwrap(),
            HashMap::from([("old".to_owned(), 1)])
        );

        let path = dir.path().join("d-peer").join(segment_name(1));
        crate::util::write_atomic(&path, &segment_bytes(&[("new", b"two"), ("new", b"three")]))
            .unwrap();
        assert_eq!(reader.doc_ids().unwrap(), HashSet::from(["new".to_owned()]));
        assert_eq!(
            other_reader.record_counts().unwrap(),
            HashMap::from([("new".to_owned(), 2)])
        );
    }

    #[test]
    fn a_failed_refresh_does_not_keep_an_obsolete_pack_proof() {
        use crate::vault::marks;

        let dir = tempfile::tempdir().unwrap();
        let peer = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-peer").unwrap());
        let reader = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-reader").unwrap());
        let doc = "md:i-x";
        let original = b"original ciphertext";
        peer.append_sealed(doc, original).unwrap();
        marks::mark_opened(&reader, &["i-x"]).unwrap();
        let pack = b"packed ciphertext";
        let mut bytes = PACK_MAGIC.to_vec();
        bytes.extend_from_slice(&LOG_VERSION.to_le_bytes());
        bytes.extend_from_slice(&encode_record(RecordKind::Sealed, doc, pack).unwrap());
        let ciphertext_end = bytes.len();
        let mappings = encode_sources(
            record_digest(RecordKind::Sealed as u8, pack),
            &[record_digest(RecordKind::Sealed as u8, original)],
        );
        bytes.extend_from_slice(&encode_record(RecordKind::Sources, doc, &mappings).unwrap());
        let path = peer.device_dir().join(pack_name(1));
        fs::write(&path, &bytes).unwrap();
        fs::remove_file(peer.device_dir().join(segment_name(1))).unwrap();
        assert!(!reader.stays_sealed(doc).unwrap());

        // The provider replaces the pack before a later file fails the refresh.
        fs::write(&path, &bytes[..ciphertext_end]).unwrap();
        let invalid = peer.device_dir().join(segment_name(2));
        fs::write(&invalid, b"invalid log header").unwrap();
        assert!(reader.refresh().is_err());
        fs::remove_file(invalid).unwrap();

        let fresh = CrdtLog::new(dir.path().to_owned(), reader.device().clone());
        assert!(fresh.stays_sealed(doc).unwrap());
        assert!(reader.stays_sealed(doc).unwrap());
        assert!(matches!(
            reader.append(RecordKind::Update, doc, b"must stay sealed"),
            Err(Error::Locked)
        ));
    }

    #[test]
    fn an_equal_length_replacement_cannot_be_read_as_the_old_document() {
        let dir = tempfile::tempdir().unwrap();
        let peer = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-peer").unwrap());
        let reader = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-reader").unwrap());
        peer.append(RecordKind::Update, "old", b"one").unwrap();
        let path = dir.path().join("d-peer").join(segment_name(1));
        let modified = fs::metadata(&path).unwrap().modified().unwrap();
        let mut seen = Default::default();
        assert_eq!(reader.read_others(&mut seen).unwrap().len(), 1);
        assert_eq!(reader.read_doc("old").unwrap(), vec![b"one".to_vec()]);

        crate::util::write_atomic(&path, &segment_bytes(&[("new", b"two")])).unwrap();
        OpenOptions::new()
            .write(true)
            .open(&path)
            .unwrap()
            .set_modified(modified)
            .unwrap();
        assert!(reader.read_doc("old").unwrap().is_empty());
        assert!(reader.has_doc("new").unwrap());
        assert_eq!(reader.read_doc("new").unwrap(), vec![b"two".to_vec()]);
        assert_eq!(reader.read_others(&mut seen).unwrap()[0].doc_id, "new");
    }

    #[test]
    fn an_equal_size_marks_replacement_revokes_a_cached_opening() {
        use crate::vault::marks::{MARKS_DOC, SealState, mark_opened, seal_state};
        let dir = tempfile::tempdir().unwrap();
        let log = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        log.append_sealed("md:i-x", b"sealed").unwrap();
        mark_opened(&log, &["i-x"]).unwrap();
        assert_eq!(seal_state(&log, "i-x"), SealState::Opened);
        assert!(!log.stays_sealed("md:i-x").unwrap());
        let path = dir.path().join("d-a").join(segment_name(1));
        let mut bytes = fs::read(&path).unwrap();
        let (records, _) = parse_located(&bytes, &path, HEADER_LEN).unwrap();
        let (offset, mut mark) = records
            .into_iter()
            .find(|(_, r)| r.doc_id == MARKS_DOC)
            .unwrap();
        let verb = mark
            .data
            .windows(8)
            .position(|bytes| bytes == b"/opened/")
            .unwrap();
        mark.data[verb..verb + 8].copy_from_slice(b"/sealed/");
        let frame = encode_record(RecordKind::Update, MARKS_DOC, &mark.data).unwrap();
        let start = offset as usize;
        bytes[start..start + frame.len()].copy_from_slice(&frame);
        crate::util::write_atomic(&path, &bytes).unwrap();
        assert_eq!(seal_state(&log, "i-x"), SealState::Sealed);
        assert!(log.stays_sealed("md:i-x").unwrap());
    }

    #[test]
    fn a_read_of_a_later_document_detects_damage_before_it() {
        let dir = tempfile::tempdir().unwrap();
        let log = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        log.append(RecordKind::Update, "first", b"corrupt me")
            .unwrap();
        log.append(RecordKind::Update, "second", b"later").unwrap();
        assert_eq!(log.read_doc("second").unwrap(), vec![b"later".to_vec()]);
        let path = dir.path().join("d-a").join(segment_name(1));
        let mut bytes = fs::read(&path).unwrap();
        bytes[HEADER_LEN as usize + 4 + 3 + "first".len()] ^= 1;
        bytes.extend_from_slice(&encode_record(RecordKind::Update, "third", b"tail").unwrap());
        fs::write(&path, bytes).unwrap();
        assert!(log.read_doc("second").unwrap().is_empty());
        assert!(!log.has_doc("third").unwrap());
        assert!(!log.has_doc("first").unwrap());
    }

    #[test]
    fn damaged_record_stops_reading() {
        let dir = tempfile::tempdir().unwrap();
        let log = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        log.append(RecordKind::Update, "doc", b"first").unwrap();
        log.append(RecordKind::Update, "doc", b"second").unwrap();
        let seg = dir.path().join("d-a").join("seg-000001.log");
        let mut bytes = fs::read(&seg).unwrap();
        let last = bytes.len() - 6;
        bytes[last] ^= 0xff;
        fs::write(&seg, &bytes).unwrap();
        assert_eq!(log.read_doc("doc").unwrap(), vec![b"first".to_vec()]);
    }

    #[test]
    fn an_in_place_equal_length_replacement_with_same_mtime_is_detected() {
        let dir = tempfile::tempdir().unwrap();
        let peer = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-peer").unwrap());
        let reader = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-reader").unwrap());
        peer.append(RecordKind::Update, "old", b"one").unwrap();
        let path = dir.path().join("d-peer").join(segment_name(1));
        let modified = fs::metadata(&path).unwrap().modified().unwrap();
        let mut seen = Default::default();
        assert_eq!(reader.read_others(&mut seen).unwrap().len(), 1);
        assert_eq!(reader.read_doc("old").unwrap(), vec![b"one".to_vec()]);

        // Overwrite the same file in place with identical byte length and mtime.
        fs::write(&path, segment_bytes(&[("new", b"two")])).unwrap();
        OpenOptions::new()
            .write(true)
            .open(&path)
            .unwrap()
            .set_modified(modified)
            .unwrap();
        assert!(reader.read_doc("old").unwrap().is_empty());
        assert!(reader.has_doc("new").unwrap());
        assert_eq!(reader.read_doc("new").unwrap(), vec![b"two".to_vec()]);
        assert_eq!(reader.read_others(&mut seen).unwrap()[0].doc_id, "new");
    }

    #[test]
    fn appends_keep_index_consistent_and_still_detect_corruption() {
        let dir = tempfile::tempdir().unwrap();
        let log = CrdtLog::new(dir.path().to_owned(), DeviceId::parse("d-a").unwrap());
        for i in 0..32u32 {
            log.append(RecordKind::Update, "doc", &i.to_le_bytes())
                .unwrap();
        }
        assert_eq!(log.read_doc("doc").unwrap().len(), 32);
        log.refresh().unwrap();
        assert_eq!(log.read_doc("doc").unwrap().len(), 32);

        let seg = dir.path().join("d-a").join(segment_name(1));
        let mut bytes = fs::read(&seg).unwrap();
        let last = bytes.len() - 6;
        bytes[last] ^= 0xff;
        fs::write(&seg, &bytes).unwrap();
        assert_eq!(log.read_doc("doc").unwrap().len(), 31);
    }

    #[cfg(windows)]
    #[test]
    fn missing_usn_never_reports_unchanged() {
        let stamp = FileStamp {
            len: 64,
            modified: Some(SystemTime::UNIX_EPOCH),
            identity: Some((1, 42)),
            usn: None,
        };
        assert!(!stamp.unchanged(&stamp));
    }
}
