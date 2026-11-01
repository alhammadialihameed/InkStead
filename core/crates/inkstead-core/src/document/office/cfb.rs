// SPDX-License-Identifier: GPL-3.0-or-later

//! Compound files ([MS-CFB]), the container of Office 97 to 2003 files and
//! of password protected Office Open XML files: a small FAT file system in
//! one file. Only reading streams by name is needed here.

use super::{DAMAGED, err};
use crate::error::Result;

const FREE: u32 = 0xFFFF_FFFF;
const END_OF_CHAIN: u32 = 0xFFFF_FFFE;
/// Sector ids from here on are markers, not sectors.
const MAX_SECTOR: u32 = 0xFFFF_FFFA;

pub(super) struct Cfb<'a> {
    data: &'a [u8],
    shift: u32,
    fat: Vec<u32>,
    mini_fat: Vec<u32>,
    mini_stream: Vec<u8>,
    mini_cutoff: u64,
    entries: Vec<Entry>,
}

struct Entry {
    name: String,
    kind: u8,
    start: u32,
    size: u64,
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

impl<'a> Cfb<'a> {
    pub(super) fn open(data: &'a [u8]) -> Result<Cfb<'a>> {
        Self::parse(data).ok_or_else(|| err(DAMAGED))
    }

    fn parse(data: &'a [u8]) -> Option<Cfb<'a>> {
        let shift = u32::from(u16_at(data, 0x1E)?);
        if shift != 9 && shift != 12 {
            return None;
        }
        let mini_shift = u16_at(data, 0x20)?;
        if mini_shift != 6 {
            return None;
        }
        let mut cfb = Cfb {
            data,
            shift,
            fat: Vec::new(),
            mini_fat: Vec::new(),
            mini_stream: Vec::new(),
            mini_cutoff: u64::from(u32_at(data, 0x38)?),
            entries: Vec::new(),
        };
        let sector_size = 1usize << shift;
        let sectors = data.len() / sector_size;
        // The FAT's own sectors: 109 in the header, the rest in the DIFAT
        // chain.
        let mut fat_sectors: Vec<u32> = (0..109)
            .filter_map(|i| u32_at(data, 0x4C + i * 4))
            .filter(|s| *s <= MAX_SECTOR)
            .collect();
        let mut difat = u32_at(data, 0x44)?;
        let mut guard = 0;
        while difat <= MAX_SECTOR && guard <= sectors {
            let sector = cfb.sector(difat)?;
            let per = sector_size / 4 - 1;
            fat_sectors.extend(
                (0..per)
                    .filter_map(|i| u32_at(sector, i * 4))
                    .filter(|s| *s <= MAX_SECTOR),
            );
            difat = u32_at(sector, per * 4)?;
            guard += 1;
        }
        for s in fat_sectors {
            let sector = cfb.sector(s)?;
            cfb.fat
                .extend((0..sector_size / 4).filter_map(|i| u32_at(sector, i * 4)));
        }
        let dir = cfb.chain_bytes(u32_at(data, 0x30)?, None)?;
        for raw in dir.chunks_exact(128) {
            let len = usize::from(u16_at(raw, 0x40)?).min(64);
            let units: Vec<u16> = (0..len.saturating_sub(2) / 2)
                .filter_map(|i| u16_at(raw, i * 2))
                .collect();
            cfb.entries.push(Entry {
                name: String::from_utf16_lossy(&units),
                kind: raw[0x42],
                start: u32_at(raw, 0x74)?,
                // Version 3 files may have garbage in the high half.
                size: if shift == 9 {
                    u64::from(u32_at(raw, 0x78)?)
                } else {
                    u64_at(raw, 0x78)?
                },
            });
        }
        let root = cfb.entries.first().filter(|e| e.kind == 5)?;
        let (root_start, root_size) = (root.start, root.size);
        if root_start <= MAX_SECTOR {
            cfb.mini_stream = cfb.chain_bytes(root_start, Some(root_size))?;
        }
        let mini_fat_start = u32_at(data, 0x3C)?;
        if mini_fat_start <= MAX_SECTOR {
            let bytes = cfb.chain_bytes(mini_fat_start, None)?;
            cfb.mini_fat = (0..bytes.len() / 4)
                .filter_map(|i| u32_at(&bytes, i * 4))
                .collect();
        }
        Some(cfb)
    }

    fn sector(&self, id: u32) -> Option<&'a [u8]> {
        let size = 1usize << self.shift;
        let at = (id as usize + 1).checked_mul(size)?;
        self.data.get(at..at + size)
    }

    /// The bytes of a chain of sectors, cut to `size` when given.
    fn chain_bytes(&self, start: u32, size: Option<u64>) -> Option<Vec<u8>> {
        let mut out = Vec::new();
        let mut cur = start;
        let mut steps = 0usize;
        while cur != END_OF_CHAIN && cur != FREE {
            if steps > self.fat.len().max(1) {
                return None;
            }
            out.extend_from_slice(self.sector(cur)?);
            if size.is_some_and(|s| out.len() as u64 >= s) {
                break;
            }
            cur = *self.fat.get(cur as usize)?;
            steps += 1;
        }
        if let Some(s) = size {
            out.truncate(s as usize);
        }
        Some(out)
    }

    fn mini_chain_bytes(&self, start: u32, size: u64) -> Option<Vec<u8>> {
        let mut out = Vec::new();
        let mut cur = start;
        let mut steps = 0usize;
        while cur != END_OF_CHAIN && cur != FREE && (out.len() as u64) < size {
            if steps > self.mini_fat.len() {
                return None;
            }
            let at = cur as usize * 64;
            out.extend_from_slice(self.mini_stream.get(at..at + 64)?);
            cur = *self.mini_fat.get(cur as usize)?;
            steps += 1;
        }
        out.truncate(size as usize);
        Some(out)
    }

    pub(super) fn has(&self, name: &str) -> bool {
        self.entries.iter().any(|e| e.kind == 2 && e.name == name)
    }

    /// A stream by name (the first one: the names this module asks for
    /// are unique in a file).
    pub(super) fn stream(&self, name: &str) -> Option<Vec<u8>> {
        let e = self
            .entries
            .iter()
            .find(|e| e.kind == 2 && e.name == name)?;
        if e.size < self.mini_cutoff {
            self.mini_chain_bytes(e.start, e.size)
        } else {
            self.chain_bytes(e.start, Some(e.size))
        }
    }
}
