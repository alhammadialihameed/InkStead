// SPDX-License-Identifier: GPL-3.0-or-later

//! Office 97 to 2003 files: the text of `.doc` ([MS-DOC], the piece
//! table), the cells of `.xls` ([MS-XLS], BIFF8) and the text of `.ppt`
//! ([MS-PPT], the text atoms). Styles are not read, so a `.doc` has no
//! headings; Word 95 and Excel 95 files are not supported.

use std::collections::BTreeMap;

use super::cfb::Cfb;
use super::{
    DAMAGED, MAX_CELLS, NOT_SUPPORTED, NumberKind, OfficeText, PASSWORD_PROTECTED, block,
    cell_number, err, sheet_blocks,
};
use crate::document::web::{Block, BlockKind};
use crate::error::Result;

fn u16_at(b: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_le_bytes(b.get(at..at + 2)?.try_into().ok()?))
}

fn u32_at(b: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_le_bytes(b.get(at..at + 4)?.try_into().ok()?))
}

pub(super) fn read(bytes: &[u8]) -> Result<OfficeText> {
    let cfb = Cfb::open(bytes)?;
    // Password protected Office Open XML files are compound files with the
    // encrypted package inside.
    if cfb.has("EncryptedPackage") || cfb.has("EncryptionInfo") {
        return Err(err(PASSWORD_PROTECTED));
    }
    let blocks = if cfb.has("WordDocument") {
        word(&cfb)?
    } else if cfb.has("Workbook") {
        excel(&cfb)?
    } else if cfb.has("PowerPoint Document") {
        powerpoint(&cfb)?
    } else {
        // Excel 95 (`Book`), Works, Visio and other compound files.
        return Err(err(NOT_SUPPORTED));
    };
    Ok(OfficeText {
        title: None,
        blocks,
    })
}

/// Windows-1252, the code page of compressed `.doc` text and of 8-bit
/// `.xls` and `.ppt` strings.
fn cp1252(b: u8) -> char {
    const HIGH: [u16; 32] = [
        0x20AC, 0xFFFD, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160,
        0x2039, 0x0152, 0xFFFD, 0x017D, 0xFFFD, 0xFFFD, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022,
        0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0xFFFD, 0x017E, 0x0178,
    ];
    if (0x80..0xA0).contains(&b) {
        char::from_u32(u32::from(HIGH[usize::from(b - 0x80)])).unwrap_or('\u{FFFD}')
    } else {
        char::from(b)
    }
}

fn utf16(b: &[u8]) -> String {
    let units: Vec<u16> = b
        .chunks_exact(2)
        .map(|c| u16::from_le_bytes([c[0], c[1]]))
        .collect();
    String::from_utf16_lossy(&units)
}

// MARK: Word

fn word(cfb: &Cfb) -> Result<Vec<Block>> {
    let wd = cfb.stream("WordDocument").ok_or_else(|| err(DAMAGED))?;
    if u16_at(&wd, 0) != Some(0xA5EC) {
        return Err(err(DAMAGED));
    }
    let nfib = u16_at(&wd, 2).unwrap_or(0);
    let flags = u16_at(&wd, 0x0A).unwrap_or(0);
    if flags & 0x0100 != 0 {
        return Err(err(PASSWORD_PROTECTED));
    }
    // Word 6 and 95 have another layout.
    if nfib < 0x00C1 && nfib != 0x0065 && nfib != 0x0068 {
        return Err(err(NOT_SUPPORTED));
    }
    let table = cfb
        .stream(if flags & 0x0200 != 0 {
            "1Table"
        } else {
            "0Table"
        })
        .ok_or_else(|| err(DAMAGED))?;
    let text = piece_text(&wd, &table).ok_or_else(|| err(DAMAGED))?;
    Ok(word_blocks(&text))
}

/// The main document text from the piece table (the CLX), as stored:
/// paragraph marks, cell marks and field characters included.
fn piece_text(wd: &[u8], table: &[u8]) -> Option<String> {
    // FibBase (32 bytes), then the counted arrays up to FibRgFcLcb.
    let csw = usize::from(u16_at(wd, 32)?);
    let lw_at = 34 + csw * 2;
    let cslw = usize::from(u16_at(wd, lw_at)?);
    let rg_lw = lw_at + 2;
    let ccp_text = u32_at(wd, rg_lw + 3 * 4)? as usize;
    let fc_lcb = rg_lw + cslw * 4 + 2;
    let fc_clx = u32_at(wd, fc_lcb + 33 * 8)? as usize;
    let lcb_clx = u32_at(wd, fc_lcb + 33 * 8 + 4)? as usize;
    let clx = table.get(fc_clx..fc_clx.checked_add(lcb_clx)?)?;
    let mut at = 0;
    let plc = loop {
        match *clx.get(at)? {
            // Prc: property changes, skipped.
            0x01 => at += 3 + usize::from(u16_at(clx, at + 1)?),
            0x02 => {
                let len = u32_at(clx, at + 1)? as usize;
                break clx.get(at + 5..at + 5 + len)?;
            }
            _ => return None,
        }
    };
    let n = plc.len().checked_sub(4)? / 12;
    let mut out = String::new();
    for i in 0..n {
        let cp_start = u32_at(plc, i * 4)? as usize;
        if cp_start >= ccp_text {
            break;
        }
        let cp_end = (u32_at(plc, (i + 1) * 4)? as usize).min(ccp_text);
        let count = cp_end.saturating_sub(cp_start);
        let pcd = (n + 1) * 4 + i * 8;
        let fc = u32_at(plc, pcd + 2)?;
        if fc & 0x4000_0000 != 0 {
            let from = (fc & !0x4000_0000) as usize / 2;
            let bytes = wd.get(from..from + count)?;
            out.extend(bytes.iter().map(|b| cp1252(*b)));
        } else {
            let from = fc as usize;
            out.push_str(&utf16(wd.get(from..from + count * 2)?));
        }
    }
    Some(out)
}

/// Blocks from stored Word text: `\r` ends a paragraph, `\x07` a cell and
/// `\x07\x07` a row (the row mark follows the last cell mark). Field codes
/// (between `\x13` and `\x14`) are dropped, their results kept.
fn word_blocks(text: &str) -> Vec<Block> {
    let mut out = Vec::new();
    let mut cur = String::new();
    let mut cells: Vec<String> = Vec::new();
    // For each open field: still in its code part.
    let mut fields: Vec<bool> = Vec::new();
    let mut chars = text.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '\u{13}' => fields.push(true),
            '\u{14}' => {
                if let Some(code) = fields.last_mut() {
                    *code = false;
                }
            }
            '\u{15}' => {
                fields.pop();
            }
            _ if fields.iter().any(|code| *code) => {}
            '\r' | '\u{0C}' => {
                if cells.is_empty() {
                    out.push(block(BlockKind::Paragraph, std::mem::take(&mut cur)));
                } else {
                    // A paragraph inside a cell.
                    cur.push(' ');
                }
            }
            '\u{07}' => {
                cells.push(std::mem::take(&mut cur));
                if chars.peek() == Some(&'\u{07}') {
                    chars.next();
                    out.push(block(BlockKind::Cells, cells.join("\t")));
                    cells.clear();
                }
            }
            '\u{0B}' | '\t' | '\u{A0}' => cur.push(' '),
            '\u{1E}' => cur.push('-'),
            '\u{1F}' => {}
            c if (c as u32) < 0x20 => {}
            c => cur.push(c),
        }
    }
    if !cells.is_empty() {
        cells.push(cur);
        out.push(block(BlockKind::Cells, cells.join("\t")));
    } else {
        out.push(block(BlockKind::Paragraph, cur));
    }
    out
}

// MARK: Excel

/// A BIFF record: its type and data.
struct Record<'a> {
    kind: u16,
    data: &'a [u8],
}

fn records(stream: &[u8], from: usize) -> impl Iterator<Item = Record<'_>> {
    let mut at = from;
    std::iter::from_fn(move || {
        let kind = u16_at(stream, at)?;
        let len = usize::from(u16_at(stream, at + 2)?);
        let data = stream.get(at + 4..at + 4 + len)?;
        at += 4 + len;
        Some(Record { kind, data })
    })
}

/// Reads a string that may run on into CONTINUE records: at the start of
/// each continued part with characters, a new flags byte says how wide the
/// characters are.
struct Segments<'a> {
    parts: Vec<&'a [u8]>,
    part: usize,
    at: usize,
}

impl<'a> Segments<'a> {
    fn byte(&mut self) -> Option<u8> {
        while self.at >= self.parts.get(self.part)?.len() {
            self.part += 1;
            self.at = 0;
        }
        let b = self.parts[self.part][self.at];
        self.at += 1;
        Some(b)
    }

    fn u16(&mut self) -> Option<u16> {
        Some(u16::from_le_bytes([self.byte()?, self.byte()?]))
    }

    fn u32(&mut self) -> Option<u32> {
        Some(u32::from_le_bytes([
            self.byte()?,
            self.byte()?,
            self.byte()?,
            self.byte()?,
        ]))
    }

    fn skip(&mut self, mut n: usize) -> Option<()> {
        while n > 0 {
            let part = self.parts.get(self.part)?;
            let left = part.len() - self.at.min(part.len());
            if left == 0 {
                self.part += 1;
                self.at = 0;
                continue;
            }
            let step = left.min(n);
            self.at += step;
            n -= step;
        }
        Some(())
    }

    fn chars(&mut self, count: usize, mut wide: bool) -> Option<String> {
        let mut units: Vec<u16> = Vec::with_capacity(count);
        while units.len() < count {
            let part = self.parts.get(self.part)?;
            if self.at >= part.len() {
                self.part += 1;
                self.at = 0;
                let flags = self.parts.get(self.part)?.first()?;
                wide = flags & 0x01 != 0;
                self.at = 1;
                continue;
            }
            if wide {
                units.push(self.u16()?);
            } else {
                units.push(cp1252(self.byte()?) as u32 as u16);
            }
        }
        Some(String::from_utf16_lossy(&units))
    }

    /// An XLUnicodeRichExtendedString (the shared strings).
    fn rich_string(&mut self) -> Option<String> {
        let count = usize::from(self.u16()?);
        let flags = self.byte()?;
        let runs = if flags & 0x08 != 0 { self.u16()? } else { 0 };
        let ext = if flags & 0x04 != 0 { self.u32()? } else { 0 };
        let text = self.chars(count, flags & 0x01 != 0)?;
        self.skip(usize::from(runs) * 4 + ext as usize)?;
        Some(text)
    }
}

/// An XLUnicodeString (16-bit count) or ShortXLUnicodeString (8-bit) in
/// one record.
fn plain_string(data: &[u8], at: usize, short: bool) -> Option<String> {
    let (count, flags_at) = if short {
        (usize::from(*data.get(at)?), at + 1)
    } else {
        (usize::from(u16_at(data, at)?), at + 2)
    };
    let flags = *data.get(flags_at)?;
    let from = flags_at + 1;
    Some(if flags & 0x01 != 0 {
        utf16(data.get(from..from + count * 2)?)
    } else {
        data.get(from..from + count)?
            .iter()
            .map(|b| cp1252(*b))
            .collect()
    })
}

/// An RK number: a shortened float or a 30-bit integer, maybe divided by
/// 100.
fn rk(v: u32) -> f64 {
    let n = if v & 0x02 != 0 {
        f64::from((v as i32) >> 2)
    } else {
        f64::from_bits(u64::from(v & 0xFFFF_FFFC) << 32)
    };
    if v & 0x01 != 0 { n / 100.0 } else { n }
}

const BOF: u16 = 0x0809;
const EOF: u16 = 0x000A;
const FILEPASS: u16 = 0x002F;
const BOUNDSHEET: u16 = 0x0085;
const SST: u16 = 0x00FC;
const CONTINUE: u16 = 0x003C;
const FORMAT: u16 = 0x041E;
const XF: u16 = 0x00E0;
const DATEMODE: u16 = 0x0022;
const LABELSST: u16 = 0x00FD;
const LABEL: u16 = 0x0204;
const NUMBER: u16 = 0x0203;
const RK: u16 = 0x027E;
const MULRK: u16 = 0x00BD;
const BOOLERR: u16 = 0x0205;
const FORMULA: u16 = 0x0006;
const STRING: u16 = 0x0207;

fn excel(cfb: &Cfb) -> Result<Vec<Block>> {
    let wb = cfb.stream("Workbook").ok_or_else(|| err(DAMAGED))?;
    let first = records(&wb, 0).next().ok_or_else(|| err(DAMAGED))?;
    // BIFF8 only (version 0x0600 in the first BOF).
    if first.kind != BOF || u16_at(first.data, 0) != Some(0x0600) {
        return Err(err(NOT_SUPPORTED));
    }
    let mut sheets: Vec<(String, usize)> = Vec::new();
    let mut shared: Vec<String> = Vec::new();
    let mut codes: BTreeMap<u16, String> = BTreeMap::new();
    let mut xf_formats: Vec<u16> = Vec::new();
    let mut date1904 = false;
    let all: Vec<Record> = records(&wb, 0).take_while(|r| r.kind != EOF).collect();
    let mut i = 0;
    while i < all.len() {
        let r = &all[i];
        match r.kind {
            FILEPASS => return Err(err(PASSWORD_PROTECTED)),
            BOUNDSHEET => {
                // Worksheets only (type 0), not hidden ones.
                if let (Some(pos), Some(state), Some(kind)) =
                    (u32_at(r.data, 0), r.data.get(4), r.data.get(5))
                    && *kind == 0
                    && state & 0x03 == 0
                    && let Some(name) = plain_string(r.data, 6, true)
                {
                    sheets.push((name, pos as usize));
                }
            }
            SST => {
                let mut parts = vec![r.data];
                while all.get(i + 1).is_some_and(|n| n.kind == CONTINUE) {
                    i += 1;
                    parts.push(all[i].data);
                }
                let mut seg = Segments {
                    parts,
                    part: 0,
                    at: 8,
                };
                let unique = u32_at(r.data, 4).unwrap_or(0) as usize;
                for _ in 0..unique.min(1_000_000) {
                    match seg.rich_string() {
                        Some(s) => shared.push(s),
                        None => break,
                    }
                }
            }
            FORMAT => {
                if let (Some(id), Some(code)) = (u16_at(r.data, 0), plain_string(r.data, 2, false))
                {
                    codes.insert(id, code);
                }
            }
            XF => xf_formats.push(u16_at(r.data, 2).unwrap_or(0)),
            DATEMODE => date1904 = u16_at(r.data, 0) == Some(1),
            _ => {}
        }
        i += 1;
    }
    let kinds: Vec<NumberKind> = xf_formats
        .iter()
        .map(|id| NumberKind::of(*id, codes.get(id).map(String::as_str)))
        .collect();
    let number = |xf: u16, v: f64| {
        cell_number(
            v,
            kinds.get(usize::from(xf)).copied().unwrap_or_default(),
            date1904,
        )
    };
    let mut out = Vec::new();
    let mut budget = MAX_CELLS;
    for (name, pos) in sheets {
        let mut cells: BTreeMap<(u32, u32), String> = BTreeMap::new();
        let mut pending_string: Option<(u32, u32)> = None;
        for r in records(&wb, pos).skip(1) {
            if r.kind == EOF || r.kind == BOF {
                break;
            }
            let d = r.data;
            let at = |d: &[u8]| -> Option<(u32, u32, u16)> {
                Some((
                    u32::from(u16_at(d, 0)?),
                    u32::from(u16_at(d, 2)?),
                    u16_at(d, 4)?,
                ))
            };
            match r.kind {
                LABELSST => {
                    if let (Some((row, col, _)), Some(isst)) = (at(d), u32_at(d, 6))
                        && let Some(s) = shared.get(isst as usize)
                    {
                        cells.insert((row, col), s.clone());
                    }
                }
                LABEL => {
                    if let (Some((row, col, _)), Some(s)) = (at(d), plain_string(d, 6, false)) {
                        cells.insert((row, col), s);
                    }
                }
                NUMBER => {
                    if let (Some((row, col, xf)), Some(bytes)) = (at(d), d.get(6..14)) {
                        let v = f64::from_le_bytes(bytes.try_into().unwrap_or_default());
                        cells.insert((row, col), number(xf, v));
                    }
                }
                RK => {
                    if let (Some((row, col, xf)), Some(v)) = (at(d), u32_at(d, 6)) {
                        cells.insert((row, col), number(xf, rk(v)));
                    }
                }
                MULRK => {
                    if let (Some(row), Some(first)) = (u16_at(d, 0), u16_at(d, 2)) {
                        let n = d.len().saturating_sub(6) / 6;
                        for k in 0..n {
                            if let (Some(xf), Some(v)) =
                                (u16_at(d, 4 + k * 6), u32_at(d, 6 + k * 6))
                            {
                                cells.insert(
                                    (u32::from(row), u32::from(first) + k as u32),
                                    number(xf, rk(v)),
                                );
                            }
                        }
                    }
                }
                BOOLERR => {
                    if let (Some((row, col, _)), Some(v), Some(is_err)) =
                        (at(d), d.get(6), d.get(7))
                    {
                        let text = match (is_err, v) {
                            (0, 0) => "FALSE".to_owned(),
                            (0, _) => "TRUE".to_owned(),
                            _ => error_text(*v).to_owned(),
                        };
                        cells.insert((row, col), text);
                    }
                }
                FORMULA => {
                    if let (Some((row, col, xf)), Some(v)) = (at(d), d.get(6..14)) {
                        if v[6] == 0xFF && v[7] == 0xFF {
                            match v[0] {
                                0 => pending_string = Some((row, col)),
                                1 => {
                                    let t = if v[2] != 0 { "TRUE" } else { "FALSE" };
                                    cells.insert((row, col), t.into());
                                }
                                2 => {
                                    cells.insert((row, col), error_text(v[2]).into());
                                }
                                _ => {}
                            }
                        } else {
                            let f = f64::from_le_bytes(v.try_into().unwrap_or_default());
                            cells.insert((row, col), number(xf, f));
                        }
                    }
                }
                STRING => {
                    if let (Some(cell), Some(s)) =
                        (pending_string.take(), plain_string(d, 0, false))
                    {
                        cells.insert(cell, s);
                    }
                }
                _ => {}
            }
        }
        sheet_blocks(&name, &cells, &mut budget, &mut out);
    }
    Ok(out)
}

fn error_text(code: u8) -> &'static str {
    match code {
        0x00 => "#NULL!",
        0x07 => "#DIV/0!",
        0x0F => "#VALUE!",
        0x17 => "#REF!",
        0x1D => "#NAME?",
        0x24 => "#NUM!",
        _ => "#N/A",
    }
}

// MARK: PowerPoint

const DOCUMENT: u16 = 0x03E8;
const SLIDE: u16 = 0x03EE;
const SLIDE_LIST_WITH_TEXT: u16 = 0x0FF0;
const SLIDE_PERSIST: u16 = 0x03F3;
const TEXT_HEADER: u16 = 0x0F9F;
const TEXT_CHARS: u16 = 0x0FA0;
const TEXT_BYTES: u16 = 0x0FA8;

/// A PowerPoint record: version, instance, type and body.
struct PptRecord<'a> {
    container: bool,
    instance: u16,
    kind: u16,
    body: &'a [u8],
}

fn ppt_records(data: &[u8]) -> impl Iterator<Item = PptRecord<'_>> {
    let mut at = 0;
    std::iter::from_fn(move || {
        let ver_inst = u16_at(data, at)?;
        let kind = u16_at(data, at + 2)?;
        let len = u32_at(data, at + 4)? as usize;
        let body = data.get(at + 8..(at + 8).checked_add(len)?)?;
        at += 8 + len;
        Some(PptRecord {
            container: ver_inst & 0x0F == 0x0F,
            instance: ver_inst >> 4,
            kind,
            body,
        })
    })
}

/// The text of one text atom as blocks, by the kind its header gave.
fn text_blocks(kind: u32, text: &str, out: &mut Vec<Block>) {
    for para in text.split(['\r', '\n']) {
        let para = para.replace('\u{0B}', " ");
        let b = match kind {
            // Title, centered title.
            0 | 6 => block(BlockKind::Heading(1), para),
            // Body, half and quarter body.
            1 | 7 | 8 => block(BlockKind::ListItem, para),
            // Notes.
            2 => block(BlockKind::Quote, para),
            // Centered body (subtitle).
            5 => block(BlockKind::Heading(2), para),
            _ => block(BlockKind::Paragraph, para),
        };
        out.push(b);
    }
}

/// Text atoms anywhere below a record, with the kind from the text header
/// before each.
fn collect_text(data: &[u8], depth: u8, kind: &mut u32, out: &mut Vec<Block>) {
    if depth > 16 {
        return;
    }
    for r in ppt_records(data) {
        match r.kind {
            TEXT_HEADER => *kind = u32_at(r.body, 0).unwrap_or(4),
            TEXT_CHARS => text_blocks(*kind, &utf16(r.body), out),
            TEXT_BYTES => {
                let s: String = r.body.iter().map(|b| cp1252(*b)).collect();
                text_blocks(*kind, &s, out);
            }
            _ if r.container => collect_text(r.body, depth + 1, kind, out),
            _ => {}
        }
    }
}

fn powerpoint(cfb: &Cfb) -> Result<Vec<Block>> {
    let stream = cfb
        .stream("PowerPoint Document")
        .ok_or_else(|| err(DAMAGED))?;
    // Placeholder text lives in the document's slide list, one group per
    // slide; other text boxes live in the slides' drawings.
    let mut outline: Vec<Vec<Block>> = Vec::new();
    let mut drawings: Vec<Vec<Block>> = Vec::new();
    for r in ppt_records(&stream) {
        match r.kind {
            DOCUMENT => {
                for list in ppt_records(r.body) {
                    // Instance 0: the slides (1 is masters, 2 notes).
                    if list.kind != SLIDE_LIST_WITH_TEXT || list.instance != 0 {
                        continue;
                    }
                    let mut kind = 4;
                    for item in ppt_records(list.body) {
                        match item.kind {
                            SLIDE_PERSIST => outline.push(Vec::new()),
                            TEXT_HEADER => kind = u32_at(item.body, 0).unwrap_or(4),
                            TEXT_CHARS | TEXT_BYTES => {
                                if let Some(group) = outline.last_mut() {
                                    let s = if item.kind == TEXT_CHARS {
                                        utf16(item.body)
                                    } else {
                                        item.body.iter().map(|b| cp1252(*b)).collect()
                                    };
                                    text_blocks(kind, &s, group);
                                }
                            }
                            _ => {}
                        }
                    }
                }
            }
            SLIDE => {
                let mut blocks = Vec::new();
                let mut kind = 4;
                collect_text(r.body, 0, &mut kind, &mut blocks);
                drawings.push(blocks);
            }
            _ => {}
        }
    }
    let total = outline.len().max(drawings.len());
    let mut out = Vec::new();
    for i in 0..total {
        if i > 0 {
            out.push(block(BlockKind::PageBreak, ""));
        }
        out.push(block(BlockKind::Meta, format!("{} / {total}", i + 1)));
        let mut slide: Vec<Block> = outline.get(i).cloned().unwrap_or_default();
        slide.extend(drawings.get(i).cloned().unwrap_or_default());
        // Titles first, as on the slide.
        slide.sort_by_key(|b| !matches!(b.kind, BlockKind::Heading(1)));
        out.extend(slide);
    }
    if total == 0 {
        return Err(err(DAMAGED));
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn word_text_becomes_paragraphs_and_rows() {
        let text = "Intro\r\u{13} HYPERLINK \"x\" \u{14}link\u{15} here\rA\u{07}B\u{07}\u{07}C\u{07}D\u{07}\u{07}End";
        let blocks = word_blocks(text);
        let texts: Vec<(BlockKind, &str)> =
            blocks.iter().map(|b| (b.kind, b.text.as_str())).collect();
        assert_eq!(
            texts,
            vec![
                (BlockKind::Paragraph, "Intro"),
                (BlockKind::Paragraph, "link here"),
                (BlockKind::Cells, "A\tB"),
                (BlockKind::Cells, "C\tD"),
                (BlockKind::Paragraph, "End"),
            ]
        );
    }

    #[test]
    fn reads_rk_numbers() {
        // 1 as an integer, 1.5 as a float, 12.34 as an integer / 100.
        assert_eq!(rk((1 << 2) | 0x02), 1.0);
        assert_eq!(rk((1.5f64.to_bits() >> 32) as u32), 1.5);
        assert_eq!(rk((1234 << 2) | 0x03), 12.34);
    }

    #[test]
    fn continued_strings_switch_width() {
        // "abc" starts as 8-bit and continues as UTF-16 after a flags byte.
        let first: &[u8] = &[3, 0, 0, b'a'];
        let second: &[u8] = &[1, b'b', 0, b'c', 0];
        let mut seg = Segments {
            parts: vec![first, second],
            part: 0,
            at: 0,
        };
        assert_eq!(seg.rich_string().as_deref(), Some("abc"));
    }
}
