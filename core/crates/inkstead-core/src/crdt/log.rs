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
//! ```

use std::fs::{self, File, OpenOptions};
use std::io::{Read, Seek, SeekFrom, Write};
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use crate::error::{Error, IoContext, Result};
use crate::ids::DeviceId;

pub const MAGIC: &[u8; 8] = b"INKSTLOG";
pub const LOG_VERSION: u32 = 1;
const HEADER_LEN: u64 = 12;
/// A new segment is started once the current one reaches this size.
pub const MAX_SEGMENT_BYTES: u64 = 8 * 1024 * 1024;

/// Record kinds.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum RecordKind {
    /// A Yrs update (v1 encoding).
    Update = 1,
    /// Reserved for version markers (ORG-12). Not written yet.
    Checkpoint = 2,
    /// The full state of a document as one Yrs update (v1 encoding).
    Snapshot = 3,
}

/// One record read from a segment.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Record {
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
    if bytes.len() < HEADER_LEN as usize {
        // An empty or torn header: nothing valid in the file yet.
        return Ok((Vec::new(), 0));
    }
    if &bytes[..8] != MAGIC {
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
    let mut records = Vec::new();
    let mut pos = HEADER_LEN as usize;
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
        records.push(record);
        pos = start + len + 4;
    }
    Ok((records, pos as u64))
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
}

/// Reads all device logs of a library and appends to this device's log.
pub struct CrdtLog {
    root: PathBuf,
    device: DeviceId,
    writer: Mutex<Option<Writer>>,
}

impl CrdtLog {
    /// `root` is the `.inkstead/crdt/` folder.
    pub fn new(root: PathBuf, device: DeviceId) -> Self {
        CrdtLog {
            root,
            device,
            writer: Mutex::new(None),
        }
    }

    pub fn device(&self) -> &DeviceId {
        &self.device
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
                let mut writer = Writer {
                    file,
                    number,
                    len: valid,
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
        Ok(Writer {
            file,
            number,
            len: HEADER_LEN,
        })
    }

    /// Appends one record and syncs it to disk.
    pub fn append(&self, kind: RecordKind, doc_id: &str, data: &[u8]) -> Result<()> {
        let record = encode_record(kind, doc_id, data)?;
        let mut guard = self.writer.lock().unwrap_or_else(|e| e.into_inner());
        if guard.is_none() {
            *guard = Some(self.open_writer()?);
        }
        if let Some(w) = guard.as_ref()
            && w.len + record.len() as u64 > MAX_SEGMENT_BYTES
            && w.len > HEADER_LEN
        {
            let next = w.number + 1;
            *guard = Some(self.create_segment(next)?);
        }
        let path = self.device_dir();
        let Some(w) = guard.as_mut() else {
            unreachable!("writer was opened above");
        };
        let path = path.join(segment_name(w.number));
        if let Err(e) = w.file.write_all(&record).and_then(|_| w.file.sync_data()) {
            // The file may now end in a partial record; reopen on the next append.
            *guard = None;
            return Err(e).at(path);
        }
        w.len += record.len() as u64;
        Ok(())
    }

    /// Returns the data of all update and snapshot records for `doc_id`, from
    /// every device folder. Device folders are read in name order and records
    /// in file order; Yrs updates commute, so the order does not change the
    /// result.
    pub fn read_doc(&self, doc_id: &str) -> Result<Vec<Vec<u8>>> {
        let mut out = Vec::new();
        for (_, path) in self.all_segments()? {
            let bytes = fs::read(&path).at(&path)?;
            let (records, _) = parse_segment(&bytes, &path)?;
            out.extend(
                records
                    .into_iter()
                    .filter(|r| {
                        r.doc_id == doc_id
                            && (r.kind == RecordKind::Update as u8
                                || r.kind == RecordKind::Snapshot as u8)
                    })
                    .map(|r| r.data),
            );
        }
        Ok(out)
    }

    /// The ids of all documents that have at least one update or snapshot
    /// record, read in one pass over the log.
    pub fn doc_ids(&self) -> Result<std::collections::HashSet<String>> {
        let mut out = std::collections::HashSet::new();
        for (_, path) in self.all_segments()? {
            let bytes = fs::read(&path).at(&path)?;
            let (records, _) = parse_segment(&bytes, &path)?;
            out.extend(
                records
                    .into_iter()
                    .filter(|r| {
                        r.kind == RecordKind::Update as u8 || r.kind == RecordKind::Snapshot as u8
                    })
                    .map(|r| r.doc_id),
            );
        }
        Ok(out)
    }

    fn all_segments(&self) -> Result<Vec<(u32, PathBuf)>> {
        let entries = match fs::read_dir(&self.root) {
            Ok(entries) => entries,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Vec::new()),
            Err(e) => return Err(e).at(&self.root),
        };
        let mut dirs: Vec<PathBuf> = entries
            .filter_map(|e| e.ok())
            .filter(|e| e.file_type().is_ok_and(|t| t.is_dir()))
            .filter(|e| {
                e.file_name()
                    .to_str()
                    .is_some_and(|n| DeviceId::parse(n).is_ok())
            })
            .map(|e| e.path())
            .collect();
        dirs.sort();
        let mut out = Vec::new();
        for dir in dirs {
            out.extend(segments(&dir)?);
        }
        Ok(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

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
}
