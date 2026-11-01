// SPDX-License-Identifier: GPL-3.0-or-later

//! Office files as PDF (DOC-11, the core route for Android and HarmonyOS):
//! Word, Excel and PowerPoint files are read into text blocks (headings,
//! paragraphs, lists, table rows, a new page per slide or sheet), which
//! [`crate::pdf::blocks_pdf`] lays out in Inkstead Text. The PDF has real
//! text, so it can be searched, selected and highlighted.
//!
//! Why the core and not a renderer: no license-compatible library that
//! lays Office files out like Word does exists in Rust, LibreOffice is far
//! too large for an app, and neither Android nor HarmonyOS has a system
//! component that opens Office files offline (iPad's WebKit does, so the
//! iPad keeps its own route). Reading the text in the core gives both
//! platforms the same result, works offline and is tested here. The price:
//! the layout, fonts and pictures of the original are not kept; the
//! original file stays next to the PDF.
//!
//! - `.docx`, `.xlsx`, `.pptx` (and their macro and template variants) are
//!   zips of XML ([`ooxml`]).
//! - `.doc`, `.xls`, `.ppt` (Office 97 to 2003) are compound files
//!   ([`cfb`]); [`legacy`] reads their text without styles.
//!
//! The format is found from the bytes, not the name.

mod cfb;
mod legacy;
mod ooxml;
#[cfg(test)]
mod tests;

use super::web::{Block, BlockKind};
use crate::error::{Error, Result};

/// Files larger than this are not read (a 200 MB Office file is a video
/// with some text).
pub(crate) const MAX_FILE: u64 = 200 * 1024 * 1024;
/// No part of a package is unpacked beyond this (zip bombs).
const MAX_PART: u64 = 64 * 1024 * 1024;
/// Spreadsheet cells read per file; the rest is left out with a note.
const MAX_CELLS: usize = 200_000;

/// The messages the apps recognize (after `invalid argument: `).
pub const PASSWORD_PROTECTED: &str = "office: the file is password protected";
pub const NOT_SUPPORTED: &str = "office: this kind of file cannot be converted";
pub const DAMAGED: &str = "office: the file is damaged or not an Office file";
pub const NO_TEXT: &str = "office: the file has no text to convert";

/// What was read from an Office file.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct OfficeText {
    /// From the document properties, when set.
    pub title: Option<String>,
    pub blocks: Vec<Block>,
}

/// The kinds of file this module reads.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum OfficeFormat {
    Docx,
    Xlsx,
    Pptx,
    Doc,
    Xls,
    Ppt,
}

impl OfficeFormat {
    /// The format a file name suggests (for the picker and messages; the
    /// bytes decide).
    pub fn of_name(name: &str) -> Option<OfficeFormat> {
        let ext = name.rsplit_once('.')?.1.to_ascii_lowercase();
        Some(match ext.as_str() {
            "docx" | "docm" | "dotx" | "dotm" => OfficeFormat::Docx,
            "xlsx" | "xlsm" | "xltx" | "xltm" => OfficeFormat::Xlsx,
            "pptx" | "pptm" | "potx" | "potm" | "ppsx" | "ppsm" => OfficeFormat::Pptx,
            "doc" | "dot" => OfficeFormat::Doc,
            "xls" | "xlt" => OfficeFormat::Xls,
            "ppt" | "pot" | "pps" => OfficeFormat::Ppt,
            _ => return None,
        })
    }
}

pub(crate) fn err(message: &str) -> Error {
    Error::InvalidArgument(message.to_owned())
}

const ZIP_MAGIC: &[u8] = b"PK\x03\x04";
const CFB_MAGIC: &[u8] = &[0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];

/// Reads the text of an Office file.
pub fn read_office(bytes: &[u8]) -> Result<OfficeText> {
    let text = if bytes.starts_with(ZIP_MAGIC) {
        ooxml::read(bytes)?
    } else if bytes.starts_with(CFB_MAGIC) {
        legacy::read(bytes)?
    } else if bytes.starts_with(b"{\\rtf") {
        return Err(err(NOT_SUPPORTED));
    } else {
        return Err(err(DAMAGED));
    };
    let blocks = tidy(text.blocks);
    if !blocks
        .iter()
        .any(|b| b.kind != BlockKind::PageBreak && !b.text.trim().is_empty())
    {
        return Err(err(NO_TEXT));
    }
    Ok(OfficeText {
        title: text.title.filter(|t| !t.trim().is_empty()),
        blocks,
    })
}

/// Collapses whitespace, drops empty blocks and repeated or trailing page
/// breaks.
fn tidy(blocks: Vec<Block>) -> Vec<Block> {
    let mut out: Vec<Block> = Vec::with_capacity(blocks.len());
    for mut b in blocks {
        match b.kind {
            BlockKind::PageBreak => {
                if out.last().is_some_and(|l| l.kind != BlockKind::PageBreak) {
                    out.push(b);
                }
            }
            BlockKind::Cells => {
                let cells: Vec<String> = b.text.split('\t').map(collapse).collect();
                if cells.iter().any(|c| !c.is_empty()) {
                    b.text = cells.join("\t");
                    out.push(b);
                }
            }
            _ => {
                b.text = collapse(&b.text);
                if !b.text.is_empty() {
                    out.push(b);
                }
            }
        }
    }
    while out.last().is_some_and(|b| b.kind == BlockKind::PageBreak) {
        out.pop();
    }
    out
}

fn collapse(s: &str) -> String {
    s.split_whitespace().collect::<Vec<_>>().join(" ")
}

pub(crate) fn block(kind: BlockKind, text: impl Into<String>) -> Block {
    Block {
        kind,
        text: text.into(),
    }
}

/// A spreadsheet number as text: whole numbers without a point, others
/// with at most ten significant digits.
pub(crate) fn number_text(v: f64) -> String {
    if !v.is_finite() {
        return String::new();
    }
    if v.fract() == 0.0 && v.abs() < 1e15 {
        return format!("{}", v as i64);
    }
    let digits = (10 - v.abs().log10().floor() as i32 - 1).clamp(0, 15) as usize;
    let s = format!("{v:.digits$}");
    let s = if s.contains('.') {
        s.trim_end_matches('0').trim_end_matches('.').to_owned()
    } else {
        s
    };
    if s == "-0" { "0".into() } else { s }
}

/// A spreadsheet date serial as `YYYY-MM-DD` (with the time when it has
/// one). Serial 60 is the 29 February 1900 that never was.
pub(crate) fn date_text(serial: f64, date1904: bool) -> String {
    use chrono::{Duration, NaiveDate};
    if !(0.0..2_958_466.0).contains(&serial) {
        return number_text(serial);
    }
    let (base, mut days) = if date1904 {
        (NaiveDate::from_ymd_opt(1904, 1, 1), serial.floor() as i64)
    } else {
        (NaiveDate::from_ymd_opt(1899, 12, 31), serial.floor() as i64)
    };
    if !date1904 && days >= 60 {
        days -= 1;
    }
    let Some(date) = base.and_then(|b| b.checked_add_signed(Duration::days(days))) else {
        return number_text(serial);
    };
    let secs = ((serial - serial.floor()) * 86_400.0).round() as i64;
    if secs == 0 || secs >= 86_400 {
        date.format("%Y-%m-%d").to_string()
    } else if serial < 1.0 {
        format!("{:02}:{:02}", secs / 3600, secs / 60 % 60)
    } else {
        format!(
            "{} {:02}:{:02}",
            date.format("%Y-%m-%d"),
            secs / 3600,
            secs / 60 % 60
        )
    }
}

/// True for a number format code that shows a date or time: `d`, `m`,
/// `y`, `h` or `s` outside quotes, brackets and escapes (`[Red]0.00` and
/// `"days"` are not dates, `[h]:mm` is).
pub(crate) fn is_date_format(code: &str) -> bool {
    let mut in_quote = false;
    let mut chars = code.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '"' => in_quote = !in_quote,
            _ if in_quote => {}
            '\\' | '_' | '*' => {
                chars.next();
            }
            '[' => {
                let inner: String = chars.by_ref().take_while(|c| *c != ']').collect();
                let lower = inner.to_ascii_lowercase();
                if matches!(lower.as_str(), "h" | "hh" | "m" | "mm" | "s" | "ss") {
                    return true;
                }
            }
            'd' | 'D' | 'm' | 'M' | 'y' | 'Y' | 'h' | 'H' | 's' | 'S' => return true,
            // The general format and the rest of a section are not dates.
            ';' => return false,
            _ => {}
        }
    }
    false
}

/// The built-in number formats that are dates or times.
pub(crate) fn is_builtin_date(id: u16) -> bool {
    matches!(id, 14..=22 | 27..=36 | 45..=47 | 50..=58)
}

/// The built-in percent formats.
pub(crate) fn is_builtin_percent(id: u16) -> bool {
    matches!(id, 9 | 10)
}

/// A numeric cell as text in its number format.
pub(crate) fn cell_number(v: f64, format: NumberKind, date1904: bool) -> String {
    match format {
        NumberKind::Date => date_text(v, date1904),
        NumberKind::Percent => format!("{}%", number_text(v * 100.0)),
        NumberKind::Plain => number_text(v),
    }
}

/// How a number cell is shown.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) enum NumberKind {
    #[default]
    Plain,
    Date,
    Percent,
}

impl NumberKind {
    pub(crate) fn of(id: u16, code: Option<&str>) -> NumberKind {
        if let Some(code) = code {
            if is_date_format(code) {
                NumberKind::Date
            } else if code.contains('%') {
                NumberKind::Percent
            } else {
                NumberKind::Plain
            }
        } else if is_builtin_date(id) {
            NumberKind::Date
        } else if is_builtin_percent(id) {
            NumberKind::Percent
        } else {
            NumberKind::Plain
        }
    }
}

/// The cells of one sheet as blocks: the sheet name as a heading, then the
/// rows with their columns kept in place (empty rows dropped, empty
/// columns at the right cut off). `budget` is the number of cells still
/// allowed; it goes down.
pub(crate) fn sheet_blocks(
    name: &str,
    cells: &std::collections::BTreeMap<(u32, u32), String>,
    budget: &mut usize,
    out: &mut Vec<Block>,
) {
    let filled: Vec<(&(u32, u32), &String)> =
        cells.iter().filter(|(_, v)| !v.trim().is_empty()).collect();
    if filled.is_empty() {
        return;
    }
    if !out.is_empty() {
        out.push(block(BlockKind::PageBreak, ""));
    }
    out.push(block(BlockKind::Heading(1), name));
    let min_col = filled.iter().map(|((_, c), _)| *c).min().unwrap_or(0);
    let max_col = filled.iter().map(|((_, c), _)| *c).max().unwrap_or(0);
    // Columns stay in place unless the sheet is very wide.
    let aligned = max_col - min_col < 64;
    let mut row: Option<u32> = None;
    let mut line: Vec<String> = Vec::new();
    let mut left_out = 0usize;
    let flush = |line: &mut Vec<String>, out: &mut Vec<Block>| {
        if !line.is_empty() {
            out.push(block(BlockKind::Cells, line.join("\t")));
            line.clear();
        }
    };
    for ((r, c), v) in filled {
        if *budget == 0 {
            left_out += 1;
            continue;
        }
        *budget -= 1;
        if row != Some(*r) {
            flush(&mut line, out);
            row = Some(*r);
            line = if aligned {
                vec![String::new(); (max_col - min_col + 1) as usize]
            } else {
                Vec::new()
            };
        }
        if aligned {
            line[(c - min_col) as usize] = v.replace('\t', " ");
        } else {
            line.push(v.replace('\t', " "));
        }
    }
    flush(&mut line, out);
    if left_out > 0 {
        out.push(block(
            BlockKind::Meta,
            format!("{left_out} more cells are not shown."),
        ));
    }
}
