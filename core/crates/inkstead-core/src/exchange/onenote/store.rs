// SPDX-License-Identifier: GPL-3.0-or-later

//! A first look at a OneNote file before it is parsed: what kind of file
//! it is and whether its pages are password-protected.
//!
//! OneNote for Windows and Mac store a section (`.one`) and a notebook's
//! table of contents (`.onetoc2`) as a revision store ([MS-ONESTORE] 2.3):
//! a 1024-byte header followed by file node lists. A section protected
//! with a password keeps its pages encrypted; the parser would only find
//! empty pages, so the import refuses such a section with a clear message
//! instead. [MS-ONESTORE] 2.1.9 and 2.5.19: every revision manifest of an
//! encrypted object space holds an `ObjectDataEncryptionKeyV2FNDX` node
//! (0x07C), and `RevisionManifestStart6FND.odcsDefault` is 2.
//!
//! Only the header and the file node lists are read here, never the
//! objects. Files that OneNote syncs through OneDrive use another packing
//! (MS-FSSHTTPB) and are left to the parser.

use std::collections::HashSet;

/// `guidFileType` of a section, {7B5C52E4-D88C-4DA7-AEB1-5378D02996D3}, as
/// stored (the first three fields little-endian).
const SECTION: [u8; 16] = [
    0xe4, 0x52, 0x5c, 0x7b, 0x8c, 0xd8, 0xa7, 0x4d, 0xae, 0xb1, 0x53, 0x78, 0xd0, 0x29, 0x96, 0xd3,
];
/// `guidFileType` of a table of contents, {43FF2FA1-EFD9-4C76-9EE2-10EA5722765F}.
const TOC: [u8; 16] = [
    0xa1, 0x2f, 0xff, 0x43, 0xd9, 0xef, 0x76, 0x4c, 0x9e, 0xe2, 0x10, 0xea, 0x57, 0x22, 0x76, 0x5f,
];
/// `guidFileFormat` of every revision store, {109ADD3F-911B-49F5-A5D0-1791EDC8AED8}.
const FORMAT: [u8; 16] = [
    0x3f, 0xdd, 0x9a, 0x10, 0x1b, 0x91, 0xf5, 0x49, 0xa5, 0xd0, 0x17, 0x91, 0xed, 0xc8, 0xae, 0xd8,
];

const HEADER_SIZE: usize = 1024;
/// `fcrFileNodeListRoot` in the header.
const ROOT_LIST: usize = 172;

const FRAGMENT_MAGIC: u64 = 0xA456_7AB1_F5F7_F4C4;
const FRAGMENT_FOOTER: u64 = 0x8BC2_15C3_8233_BA4B;
/// Header (magic, list id, sequence number) and tail (next fragment,
/// footer) of a `FileNodeListFragment`.
const FRAGMENT_HEADER: usize = 16;
const FRAGMENT_TAIL: usize = 20;

const CHUNK_TERMINATOR: u32 = 0x0FF;
const REVISION_MANIFEST_START6: u32 = 0x01E;
const REVISION_MANIFEST_START7: u32 = 0x01F;
const ENCRYPTION_KEY: u32 = 0x07C;
/// `odcsDefault` value of an encrypted revision.
const ENCRYPTED: u16 = 0x0002;

/// Lists and nodes visited at most, so that a damaged file whose lists
/// point at each other cannot keep the check busy.
const MAX_LISTS: usize = 100_000;
const MAX_NODES: usize = 4_000_000;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(in crate::exchange) enum Kind {
    Section,
    TableOfContents,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Facts {
    pub kind: Kind,
    pub encrypted: bool,
    /// Its lists point to far more than a section holds (more than `MAX_READ` to look
    /// through): damage or a hostile file, not given to the parser.
    pub damaged: bool,
}

/// The most bytes the first look reads in all: 100,000 lists of up to 64 MB each was hundreds of
/// gigabytes of reading.
const MAX_READ: u64 = 256 * 1024 * 1024;

/// A file node list fragment is never larger than this; a reference to
/// more is damage, not data.
const MAX_FRAGMENT: u64 = 64 * 1024 * 1024;

/// Looks at the revision store in `file`, reading only the header and
/// the file node lists. `None` when it is not one (a file from OneDrive,
/// or no OneNote file at all); the parser decides then.
pub(super) fn inspect_file(file: &std::fs::File) -> Option<Facts> {
    use std::io::{Read, Seek, SeekFrom};
    let len = file.metadata().ok()?.len();
    let read = |stp: u64, cb: u64| -> Option<Vec<u8>> {
        if cb > MAX_FRAGMENT || stp.checked_add(cb)? > len {
            return None;
        }
        let mut f = file;
        f.seek(SeekFrom::Start(stp)).ok()?;
        let mut buf = vec![0u8; usize::try_from(cb).ok()?];
        f.read_exact(&mut buf).ok()?;
        Some(buf)
    };
    inspect_with(read)
}

/// [`inspect_file`] for bytes in memory.
#[cfg(test)]
pub(super) fn inspect(bytes: &[u8]) -> Option<Facts> {
    inspect_with(|stp, cb| slice(bytes, stp, cb).map(<[u8]>::to_vec))
}

fn inspect_with(read: impl Fn(u64, u64) -> Option<Vec<u8>>) -> Option<Facts> {
    let header = read(0, HEADER_SIZE as u64)?;
    if header[48..64] != FORMAT {
        return None;
    }
    let kind = match &header[0..16] {
        t if t == SECTION => Kind::Section,
        t if t == TOC => Kind::TableOfContents,
        _ => return None,
    };
    let root = chunk64x32(&header, ROOT_LIST)?;
    let (encrypted, damaged) = match walk(&read, root) {
        Some(encrypted) => (encrypted, false),
        None => (false, true),
    };
    Some(Facts {
        kind,
        encrypted,
        damaged,
    })
}

/// True when any list reachable from `root` marks an object space as
/// encrypted; `None` when the lists need more than `MAX_READ` to look through.
fn walk(read: &impl Fn(u64, u64) -> Option<Vec<u8>>, root: (u64, u64)) -> Option<bool> {
    let mut budget = MAX_READ;
    let mut queue = vec![root];
    let mut seen = HashSet::new();
    let mut nodes = 0usize;
    while let Some((stp, cb)) = queue.pop() {
        if seen.len() >= MAX_LISTS || !seen.insert(stp) {
            continue;
        }
        let mut fragment = Some((stp, cb));
        let mut hops = 0;
        while let Some((stp, cb)) = fragment.take() {
            hops += 1;
            // A fragment already read (a chain that loops back) ends it.
            if hops > 1 && (seen.len() >= MAX_LISTS || !seen.insert(stp)) {
                break;
            }
            if cb > budget {
                return None;
            }
            budget -= cb;
            let Some(data) = read(stp, cb) else {
                break;
            };
            let data = data.as_slice();
            if data.len() < FRAGMENT_HEADER + FRAGMENT_TAIL
                || u64_at(data, 0) != Some(FRAGMENT_MAGIC)
                || u64_at(data, data.len() - 8) != Some(FRAGMENT_FOOTER)
            {
                break;
            }
            let end = data.len() - FRAGMENT_TAIL;
            let mut pos = FRAGMENT_HEADER;
            while pos + 4 <= end && nodes < MAX_NODES {
                let Some(header) = u32_at(data, pos) else {
                    break;
                };
                let id = header & 0x3FF;
                let size = ((header >> 10) & 0x1FFF) as usize;
                if id == 0 || size < 4 || pos + size > end || id == CHUNK_TERMINATOR {
                    break;
                }
                nodes += 1;
                let body = &data[pos + 4..pos + size];
                // A revision manifest start holds rid (20), ridDependent
                // (20), RevisionRole (4), then odcsDefault.
                let encrypted_revision =
                    matches!(id, REVISION_MANIFEST_START6 | REVISION_MANIFEST_START7)
                        && u16_at(body, 44) == Some(ENCRYPTED);
                if id == ENCRYPTION_KEY || encrypted_revision {
                    return Some(true);
                }
                // BaseType 2: the node starts with a reference to another
                // file node list.
                if (header >> 27) & 0xF == 2 {
                    let stp_format = (header >> 23) & 0x3;
                    let cb_format = (header >> 25) & 0x3;
                    if let Some(list) = node_reference(body, stp_format, cb_format) {
                        queue.push(list);
                    }
                }
                pos += size;
            }
            let next = chunk64x32(data, end);
            if hops < MAX_LISTS {
                fragment = next;
            }
        }
    }
    Some(false)
}

/// A `FileNodeChunkReference` ([MS-ONESTORE] 2.2.4.2) in the formats the
/// node header gives.
fn node_reference(body: &[u8], stp_format: u32, cb_format: u32) -> Option<(u64, u64)> {
    let (stp, used) = match stp_format {
        0 => (u64_at(body, 0)?, 8),
        1 => (u64::from(u32_at(body, 0)?), 4),
        2 => (u64::from(u16_at(body, 0)?) * 8, 2),
        _ => (u64::from(u32_at(body, 0)?) * 8, 4),
    };
    let cb = match cb_format {
        0 => u64::from(u32_at(body, used)?),
        1 => u64_at(body, used)?,
        2 => u64::from(*body.get(used)?) * 8,
        _ => u64::from(u16_at(body, used)?) * 8,
    };
    valid(stp, cb)
}

/// A `FileChunkReference64x32` at `at`: stp (8 bytes), cb (4 bytes).
fn chunk64x32(bytes: &[u8], at: usize) -> Option<(u64, u64)> {
    valid(u64_at(bytes, at)?, u64::from(u32_at(bytes, at + 8)?))
}

/// `None` for the nil and the zero reference.
fn valid(stp: u64, cb: u64) -> Option<(u64, u64)> {
    (stp != u64::MAX && cb != 0).then_some((stp, cb))
}

#[cfg(test)]
fn slice(bytes: &[u8], stp: u64, cb: u64) -> Option<&[u8]> {
    let start = usize::try_from(stp).ok()?;
    let end = start.checked_add(usize::try_from(cb).ok()?)?;
    bytes.get(start..end)
}

fn u16_at(b: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_le_bytes(b.get(at..at + 2)?.try_into().ok()?))
}

fn u32_at(b: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_le_bytes(b.get(at..at + 4)?.try_into().ok()?))
}

fn u64_at(b: &[u8], at: usize) -> Option<u64> {
    Some(u64::from_le_bytes(b.get(at..at + 8)?.try_into().ok()?))
}

/// Builds revision stores from the spec, for the tests.
#[cfg(test)]
pub(in crate::exchange) mod build {
    use super::*;

    /// One file node: id, BaseType, and the body. A BaseType 2 node gets
    /// its list reference (8-byte stp, 4-byte cb) filled in by [`store`].
    pub struct Node {
        pub id: u32,
        pub body: Vec<u8>,
        pub child: Option<usize>,
    }

    /// A revision store of `kind` whose lists are `lists`; list 0 is the
    /// root. A node with `child: Some(i)` refers to list `i`.
    pub fn store(kind: Kind, lists: &[Vec<Node>]) -> Vec<u8> {
        let mut out = vec![0u8; HEADER_SIZE];
        out[0..16].copy_from_slice(match kind {
            Kind::Section => &SECTION,
            Kind::TableOfContents => &TOC,
        });
        out[48..64].copy_from_slice(&FORMAT);
        // Every fragment's size is known before any is placed: header,
        // nodes, tail.
        let sizes: Vec<usize> = lists
            .iter()
            .map(|l| {
                FRAGMENT_HEADER
                    + l.iter()
                        .map(|n| 4 + n.body.len() + if n.child.is_some() { 12 } else { 0 })
                        .sum::<usize>()
                    + 4
                    + FRAGMENT_TAIL
            })
            .collect();
        let mut offsets = Vec::new();
        let mut at = HEADER_SIZE;
        for s in &sizes {
            offsets.push(at);
            at += s;
        }
        for (i, list) in lists.iter().enumerate() {
            let mut f = Vec::new();
            f.extend_from_slice(&FRAGMENT_MAGIC.to_le_bytes());
            f.extend_from_slice(&(i as u32).to_le_bytes());
            f.extend_from_slice(&0u32.to_le_bytes());
            for n in list {
                let mut body = Vec::new();
                let base = if let Some(c) = n.child {
                    body.extend_from_slice(&(offsets[c] as u64).to_le_bytes());
                    body.extend_from_slice(&(sizes[c] as u32).to_le_bytes());
                    2u32
                } else {
                    0
                };
                body.extend_from_slice(&n.body);
                let size = (4 + body.len()) as u32;
                // StpFormat 0 (8 bytes), CbFormat 0 (4 bytes), Reserved 1.
                let header = n.id | (size << 10) | (base << 27) | (1 << 31);
                f.extend_from_slice(&header.to_le_bytes());
                f.extend_from_slice(&body);
            }
            let terminator = CHUNK_TERMINATOR | (4 << 10) | (1 << 31);
            f.extend_from_slice(&terminator.to_le_bytes());
            f.extend_from_slice(&u64::MAX.to_le_bytes());
            f.extend_from_slice(&0u32.to_le_bytes());
            f.extend_from_slice(&FRAGMENT_FOOTER.to_le_bytes());
            out.extend_from_slice(&f);
        }
        out[ROOT_LIST..ROOT_LIST + 8].copy_from_slice(&(offsets[0] as u64).to_le_bytes());
        out[ROOT_LIST + 8..ROOT_LIST + 12].copy_from_slice(&(sizes[0] as u32).to_le_bytes());
        out
    }

    /// A section with one object space and one revision, encrypted or not:
    /// root list → object space manifest list → revision manifest list.
    pub fn section(encrypted: bool) -> Vec<u8> {
        let gosid = vec![7u8; 20];
        let mut start6 = vec![1u8; 20];
        start6.extend_from_slice(&[0u8; 20]);
        start6.extend_from_slice(&1u32.to_le_bytes());
        start6.extend_from_slice(&(if encrypted { ENCRYPTED } else { 0 }).to_le_bytes());
        let mut revision = vec![Node {
            id: REVISION_MANIFEST_START6,
            body: start6,
            child: None,
        }];
        if encrypted {
            // Its reference points at the key data, which is not read.
            revision.push(Node {
                id: ENCRYPTION_KEY,
                body: vec![0u8; 12],
                child: None,
            });
        }
        revision.push(Node {
            id: 0x01C,
            body: Vec::new(),
            child: None,
        });
        let lists = vec![
            vec![
                Node {
                    id: 0x004,
                    body: gosid.clone(),
                    child: None,
                },
                Node {
                    id: 0x008,
                    body: gosid.clone(),
                    child: Some(1),
                },
            ],
            vec![
                Node {
                    id: 0x00C,
                    body: gosid,
                    child: None,
                },
                Node {
                    id: 0x010,
                    body: Vec::new(),
                    child: Some(2),
                },
            ],
            revision,
        ];
        store(Kind::Section, &lists)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_plain_section_is_not_encrypted() {
        let facts = inspect(&build::section(false)).unwrap();
        assert_eq!(facts.kind, Kind::Section);
        assert!(!facts.encrypted);
    }

    #[test]
    fn an_encrypted_section_is_found() {
        let facts = inspect(&build::section(true)).unwrap();
        assert!(facts.encrypted);
    }

    #[test]
    fn only_the_revision_flag_also_counts() {
        // A writer that sets odcsDefault without the key node.
        let mut start6 = vec![1u8; 40];
        start6.extend_from_slice(&1u32.to_le_bytes());
        start6.extend_from_slice(&ENCRYPTED.to_le_bytes());
        let bytes = build::store(
            Kind::Section,
            &[vec![build::Node {
                id: REVISION_MANIFEST_START6,
                body: start6,
                child: None,
            }]],
        );
        assert!(inspect(&bytes).unwrap().encrypted);
    }

    #[test]
    fn other_files_are_left_to_the_parser() {
        assert_eq!(inspect(b"not a OneNote file"), None);
        assert_eq!(inspect(&[0u8; 2048]), None);
        let mut toc = build::section(false);
        toc[0..16].copy_from_slice(&TOC);
        assert_eq!(inspect(&toc).unwrap().kind, Kind::TableOfContents);
    }

    #[test]
    fn damaged_revision_stores_never_panic() {
        let valid = build::section(true);
        for input in crate::fuzz::inputs(&valid, 2000) {
            let _ = inspect(&input);
        }
    }

    #[test]
    fn a_fragment_that_continues_into_itself_is_read_once() {
        // A root list with 1000 lists below it, each of whose fragments
        // says it continues in itself.
        let n = 1000;
        let mut lists = vec![
            (1..=n)
                .map(|i| build::Node {
                    id: 0x008,
                    body: vec![7u8; 20],
                    child: Some(i),
                })
                .collect::<Vec<_>>(),
        ];
        for _ in 0..n {
            lists.push(vec![build::Node {
                id: 0x004,
                body: vec![7u8; 20],
                child: None,
            }]);
        }
        let mut bytes = build::store(Kind::Section, &lists);
        let magic = FRAGMENT_MAGIC.to_le_bytes();
        let starts: Vec<usize> = (HEADER_SIZE..bytes.len() - 8)
            .filter(|&i| bytes[i..i + 8] == magic)
            .collect();
        for (k, &start) in starts.iter().enumerate().skip(1) {
            let end = starts.get(k + 1).copied().unwrap_or(bytes.len());
            let next = end - FRAGMENT_TAIL;
            bytes[next..next + 8].copy_from_slice(&(start as u64).to_le_bytes());
            bytes[next + 8..next + 12].copy_from_slice(&((end - start) as u32).to_le_bytes());
        }
        let (tx, rx) = std::sync::mpsc::channel();
        std::thread::spawn(move || {
            let _ = tx.send(inspect(&bytes).map(|f| f.encrypted));
        });
        let found = rx
            .recv_timeout(std::time::Duration::from_secs(5))
            .expect("the walk did not end");
        assert_eq!(found, Some(false));
    }

    /// The first look reads at most `MAX_READ` in all: 100,000 lists of up to 64 MB each was
    /// hundreds of gigabytes of reading. A section that needs more is damage.
    #[test]
    fn lists_that_need_more_than_the_budget_are_damage() {
        let mut bytes = build::section(false);
        // The root list says it is 300 MB long.
        bytes[ROOT_LIST + 8..ROOT_LIST + 12].copy_from_slice(&(300u32 << 20).to_le_bytes());
        let asked = std::cell::Cell::new(0u64);
        let facts = inspect_with(|stp, cb| {
            asked.set(asked.get() + cb);
            slice(&bytes, stp, cb).map(<[u8]>::to_vec)
        })
        .unwrap();
        assert!(facts.damaged);
        assert!(!facts.encrypted);
        assert!(
            asked.get() <= HEADER_SIZE as u64,
            "nothing past the header was read"
        );
        // A plain section is no damage.
        assert!(!inspect(&build::section(false)).unwrap().damaged);
    }

    #[test]
    fn damaged_lists_end_the_walk() {
        let mut bytes = build::section(false);
        // The root points past the end of the file.
        bytes[ROOT_LIST..ROOT_LIST + 8].copy_from_slice(&(1u64 << 40).to_le_bytes());
        assert!(!inspect(&bytes).unwrap().encrypted);
        // A list that refers to itself is read once.
        let looped = build::store(
            Kind::Section,
            &[vec![build::Node {
                id: 0x010,
                body: Vec::new(),
                child: Some(0),
            }]],
        );
        assert!(!inspect(&looped).unwrap().encrypted);
    }
}
