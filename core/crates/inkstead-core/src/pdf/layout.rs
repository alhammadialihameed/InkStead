// SPDX-License-Identifier: GPL-3.0-or-later

//! A plain text PDF from reader-view blocks (DOC-12, the core route): A4
//! pages in the app's font Inkstead Text (Latin and Arabic, shaped, with
//! the bidi algorithm), simple word wrapping, written without PDFium. The apps
//! prefer their web view's print function, which keeps the page's own
//! fonts and images; this route is for when no web view printed the page.

use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::fmt::Write as _;
use std::io::Write as _;

use super::font;
use crate::document::web::{Block, BlockKind};
use crate::error::{Error, Result};

const PAGE_W: f64 = 595.28;
const PAGE_H: f64 = 841.89;
const MARGIN: f64 = 56.0;
/// Line height as a multiple of the size; Arabic needs the room.
const LEADING: f64 = 1.5;

/// Word widths in font units, measured once.
#[derive(Default)]
struct Measure {
    cache: HashMap<String, i32>,
}

impl Measure {
    fn units(&mut self, word: &str) -> i32 {
        if let Some(w) = self.cache.get(word) {
            return *w;
        }
        let w = font::width(word);
        self.cache.insert(word.to_owned(), w);
        w
    }

    /// Width in points at `size`; words are shaped on their own (Arabic
    /// letters do not join across spaces).
    fn width(&mut self, text: &str, size: f64) -> f64 {
        let upm = font::metrics().units_per_em;
        let space = f64::from(self.units(" "));
        let mut total = 0.0;
        for (i, word) in text.split(' ').enumerate() {
            if i > 0 {
                total += space;
            }
            if !word.is_empty() {
                total += f64::from(self.units(word));
            }
        }
        total * size / upm
    }
}

/// Breaks text into lines no wider than `width` (logical order).
fn wrap(m: &mut Measure, text: &str, size: f64, width: f64) -> Vec<String> {
    let mut lines = Vec::new();
    let mut cur = String::new();
    for word in text.split_whitespace() {
        let candidate = if cur.is_empty() {
            word.to_owned()
        } else {
            format!("{cur} {word}")
        };
        if m.width(&candidate, size) <= width || cur.is_empty() {
            cur = candidate;
            // A single word wider than the line is cut.
            while m.width(&cur, size) > width && cur.chars().count() > 1 {
                let mut head = String::new();
                for c in cur.chars() {
                    let mut next = head.clone();
                    next.push(c);
                    if m.width(&next, size) > width {
                        break;
                    }
                    head = next;
                }
                if head.is_empty() {
                    break;
                }
                let rest = cur[head.len()..].to_owned();
                lines.push(head);
                cur = rest;
            }
        } else {
            lines.push(std::mem::take(&mut cur));
            cur = word.to_owned();
        }
    }
    if !cur.is_empty() {
        lines.push(cur);
    }
    lines
}

struct Line {
    text: String,
    size: f64,
    bold: bool,
    /// From the leading edge (the right for right-to-left blocks).
    indent: f64,
    /// Space before this line.
    gap: f64,
    rtl: bool,
    /// A table cell: its left edge from the margin and its width.
    col: Option<(f64, f64)>,
    /// Drawn on the same line as the one before (the next cell of a row).
    same_row: bool,
    /// Ends the page; carries no text.
    page_break: bool,
}

/// Rows with more cells than this are written as one line of text.
const MAX_COLUMNS: usize = 8;
/// Space between table columns.
const COLUMN_GAP: f64 = 6.0;

fn lines_of(title: &str, blocks: &[Block]) -> Vec<Line> {
    let width = PAGE_W - 2.0 * MARGIN;
    let mut out = Vec::new();
    let mut m = Measure::default();
    let push = |out: &mut Vec<Line>, m: &mut Measure, text: &str, size, bold, indent, gap| {
        push_wrapped(out, m, text, size, bold, indent, gap, width);
    };
    if !title.trim().is_empty() {
        push(&mut out, &mut m, title.trim(), 20.0, true, 0.0, 0.0);
    }
    for block in blocks {
        if block.kind == BlockKind::Cells {
            let cells: Vec<&str> = block.text.split('\t').map(str::trim).collect();
            if cells.iter().all(|c| c.is_empty()) {
                continue;
            }
            if cells.len() > MAX_COLUMNS {
                let text = cells
                    .iter()
                    .filter(|c| !c.is_empty())
                    .copied()
                    .collect::<Vec<_>>()
                    .join("  \u{b7}  ");
                push(&mut out, &mut m, &text, 9.5, false, 0.0, 4.0);
                continue;
            }
            out.extend(row_lines(&mut m, &cells, width));
            continue;
        }
        match block.kind {
            BlockKind::Heading(level) => {
                let size = match level {
                    1 => 17.0,
                    2 => 15.0,
                    3 => 13.0,
                    _ => 12.0,
                };
                push(&mut out, &mut m, &block.text, size, true, 0.0, 14.0);
            }
            BlockKind::Paragraph => push(&mut out, &mut m, &block.text, 11.0, false, 0.0, 8.0),
            BlockKind::ListItem => push(
                &mut out,
                &mut m,
                &format!("\u{2022} {}", block.text),
                11.0,
                false,
                14.0,
                4.0,
            ),
            BlockKind::Quote => push(&mut out, &mut m, &block.text, 11.0, false, 20.0, 8.0),
            BlockKind::Meta => push(&mut out, &mut m, &block.text, 9.5, false, 0.0, 4.0),
            BlockKind::PageBreak => out.push(Line {
                text: String::new(),
                size: 11.0,
                bold: false,
                indent: 0.0,
                gap: 0.0,
                rtl: false,
                col: None,
                same_row: false,
                page_break: true,
            }),
            BlockKind::Cells => {}
        }
    }
    out
}

/// Wraps a block of text into lines no wider than `width - indent`.
#[allow(clippy::too_many_arguments)]
fn push_wrapped(
    out: &mut Vec<Line>,
    m: &mut Measure,
    text: &str,
    size: f64,
    bold: bool,
    indent: f64,
    gap: f64,
    width: f64,
) {
    let rtl = font::paragraph_rtl(text);
    for (i, l) in wrap(m, text, size, width - indent).into_iter().enumerate() {
        out.push(Line {
            text: l,
            size,
            bold,
            indent,
            gap: if i == 0 { gap } else { 0.0 },
            rtl,
            col: None,
            same_row: false,
            page_break: false,
        });
    }
}

/// A table row in equal columns, each cell wrapped in its own column. The
/// lines of a row are emitted line by line: the first cell that has a k-th
/// line starts the line, the others follow on the same line.
fn row_lines(m: &mut Measure, cells: &[&str], width: f64) -> Vec<Line> {
    let size = match cells.len() {
        0..=3 => 10.5,
        4..=5 => 9.5,
        _ => 8.5,
    };
    let col_w = width / cells.len() as f64;
    let wrapped: Vec<Vec<String>> = cells
        .iter()
        .map(|c| wrap(m, c, size, (col_w - COLUMN_GAP).max(size)))
        .collect();
    let height = wrapped.iter().map(Vec::len).max().unwrap_or(0);
    let mut out = Vec::new();
    for k in 0..height {
        let mut started = false;
        for (i, lines) in wrapped.iter().enumerate() {
            let Some(text) = lines.get(k) else { continue };
            out.push(Line {
                rtl: font::paragraph_rtl(text),
                text: text.clone(),
                size,
                bold: false,
                indent: 0.0,
                gap: if k == 0 && !started { 5.0 } else { 0.0 },
                col: Some((i as f64 * col_w, col_w - COLUMN_GAP)),
                same_row: started,
                page_break: false,
            });
            started = true;
        }
    }
    out
}

/// A PDF object being written.
struct Writer {
    out: Vec<u8>,
    offsets: Vec<usize>,
}

impl Writer {
    fn new() -> Writer {
        let mut out = Vec::new();
        out.extend_from_slice(b"%PDF-1.7\n%\xE2\xE3\xCF\xD3\n");
        Writer {
            out,
            offsets: Vec::new(),
        }
    }

    /// Reserves an object number.
    fn reserve(&mut self) -> usize {
        self.offsets.push(0);
        self.offsets.len()
    }

    fn object(&mut self, id: usize, body: &str) {
        self.offsets[id - 1] = self.out.len();
        let _ = write!(self.out, "{id} 0 obj\n{body}\nendobj\n");
    }

    /// A stream, compressed. `extra` goes into its dictionary.
    fn stream(&mut self, id: usize, extra: &str, data: &[u8]) {
        let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
        let _ = z.write_all(data);
        let packed = z.finish().unwrap_or_default();
        self.offsets[id - 1] = self.out.len();
        let _ = write!(
            self.out,
            "{id} 0 obj\n<< /Length {} /Filter /FlateDecode{extra} >>\nstream\n",
            packed.len()
        );
        self.out.extend_from_slice(&packed);
        self.out.extend_from_slice(b"\nendstream\nendobj\n");
    }

    fn finish(mut self, root: usize, info: usize) -> Vec<u8> {
        let xref = self.out.len();
        let _ = write!(
            self.out,
            "xref\n0 {}\n0000000000 65535 f \n",
            self.offsets.len() + 1
        );
        for o in &self.offsets {
            let _ = writeln!(self.out, "{o:010} 00000 n ");
        }
        let _ = write!(
            self.out,
            "trailer\n<< /Size {} /Root {root} 0 R /Info {info} 0 R >>\nstartxref\n{xref}\n%%EOF\n",
            self.offsets.len() + 1
        );
        self.out
    }
}

fn num(v: f64) -> String {
    let s = format!("{v:.3}");
    let s = s.trim_end_matches('0').trim_end_matches('.');
    if s == "-0" { "0".into() } else { s.to_owned() }
}

/// A text string as UTF-16BE hex with a byte order mark.
fn utf16_hex(s: &str) -> String {
    let mut out = String::from("<FEFF");
    for u in s.encode_utf16() {
        let _ = write!(out, "{u:04X}");
    }
    out.push('>');
    out
}

/// The `/ToUnicode` CMap for the glyphs used.
fn to_unicode(map: &BTreeMap<u16, String>) -> String {
    let mut out = String::from(
        "/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n\
         /CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n\
         /CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n\
         1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n",
    );
    let entries: Vec<(&u16, &String)> = map.iter().filter(|(_, t)| !t.is_empty()).collect();
    for chunk in entries.chunks(100) {
        let _ = writeln!(out, "{} beginbfchar", chunk.len());
        for (gid, text) in chunk {
            let mut hex = String::new();
            for u in text.encode_utf16() {
                let _ = write!(hex, "{u:04X}");
            }
            let _ = writeln!(out, "<{gid:04X}> <{hex}>");
        }
        out.push_str("endbfchar\n");
    }
    out.push_str("endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n");
    out
}

/// Writes the PDF: A4 pages, Inkstead Text embedded as a CID font
/// (`/Identity-H`, a subset, with `/ToUnicode` so the text can be searched
/// and copied), Arabic shaped and lines in bidi order. No PDFium needed.
pub(crate) fn text_pdf(title: &str, blocks: &[Block]) -> Result<Vec<u8>> {
    write_pdf(title, &lines_of(title, blocks))
}

/// [`text_pdf`] without the title line on the first page: an Office file
/// has its own headings (DOC-11). `title` is only the PDF's `/Title`.
pub(crate) fn blocks_pdf(title: &str, blocks: &[Block]) -> Result<Vec<u8>> {
    write_pdf(title, &lines_of("", blocks))
}

fn write_pdf(title: &str, lines: &[Line]) -> Result<Vec<u8>> {
    let metrics = font::metrics();
    let upm = metrics.units_per_em;
    let mut pages: Vec<String> = Vec::new();
    let mut content = String::new();
    let mut used: BTreeMap<u16, String> = BTreeMap::new();
    let mut y = MARGIN;
    let mut row_top = MARGIN;
    let mut first = true;
    for line in lines {
        if line.page_break {
            if !first {
                pages.push(std::mem::take(&mut content));
                y = MARGIN;
                first = true;
            }
            continue;
        }
        let height = line.size * LEADING;
        let top = if line.same_row && !first {
            row_top
        } else {
            if !first && y + line.gap + height > PAGE_H - MARGIN {
                pages.push(std::mem::take(&mut content));
                y = MARGIN;
            } else if !first {
                y += line.gap;
            }
            row_top = y;
            y += height;
            y - height
        };
        first = false;
        let (glyphs, width) = font::shape_line(&line.text, line.rtl);
        let scale = line.size / upm;
        let line_w = f64::from(width) * scale;
        let x0 = match (line.col, line.rtl) {
            (Some((x, w)), true) => MARGIN + x + w - line_w,
            (Some((x, _)), false) => MARGIN + x,
            (None, true) => PAGE_W - MARGIN - line.indent - line_w,
            (None, false) => MARGIN + line.indent,
        };
        let baseline = PAGE_H - (top + line.size);
        let _ = write!(content, "BT\n/F1 {} Tf\n", num(line.size));
        if line.bold {
            let _ = writeln!(
                content,
                "2 Tr {} w 0.102 0.102 0.102 RG",
                num(line.size * 0.03)
            );
        } else {
            content.push_str("0 Tr\n");
        }
        // One text object per bidi run (and per vertical offset), the
        // glyphs placed with `TJ` adjustments: readers then rebuild the
        // logical order of right-to-left runs as for any other PDF.
        let mut i = 0;
        while i < glyphs.len() {
            let mut j = i + 1;
            while j < glyphs.len() && glyphs[j].run == glyphs[i].run && glyphs[j].y == glyphs[i].y {
                j += 1;
            }
            let seg = &glyphs[i..j];
            let _ = write!(
                content,
                "1 0 0 1 {} {} Tm [",
                num(x0 + f64::from(seg[0].x) * scale),
                num(baseline + f64::from(seg[0].y) * scale)
            );
            for (k, g) in seg.iter().enumerate() {
                let entry = used.entry(g.gid).or_default();
                if entry.is_empty() && !g.text.is_empty() {
                    // A glyph for several characters in a right-to-left
                    // run (lam alef) is read back in visual order.
                    *entry = if g.rtl && g.text.chars().count() > 1 {
                        g.text.chars().rev().collect()
                    } else {
                        g.text.clone()
                    };
                }
                let _ = write!(content, "<{:04X}>", g.gid);
                if let Some(next) = seg.get(k + 1) {
                    let gap = g.x + i32::from(font::advance(g.gid)) - next.x;
                    if gap != 0 {
                        let _ = write!(content, " {} ", num(f64::from(gap) * 1000.0 / upm));
                    }
                }
            }
            content.push_str("] TJ\n");
            i = j;
        }
        content.push_str("ET\n");
    }
    if !content.is_empty() || pages.is_empty() {
        pages.push(content);
    }

    let mut w = Writer::new();
    let catalog = w.reserve();
    let pages_id = w.reserve();
    let type0 = w.reserve();
    let cid = w.reserve();
    let descriptor = w.reserve();
    let file = w.reserve();
    let cmap = w.reserve();
    let info = w.reserve();
    let page_ids: Vec<(usize, usize)> = pages.iter().map(|_| (w.reserve(), w.reserve())).collect();

    w.object(
        catalog,
        &format!("<< /Type /Catalog /Pages {pages_id} 0 R >>"),
    );
    let kids: Vec<String> = page_ids.iter().map(|(p, _)| format!("{p} 0 R")).collect();
    w.object(
        pages_id,
        &format!(
            "<< /Type /Pages /Kids [{}] /Count {} >>",
            kids.join(" "),
            page_ids.len()
        ),
    );
    let gids: BTreeSet<u16> = used.keys().copied().collect();
    let tag: String = {
        let h = gids.iter().fold(0x811C_9DC5u32, |h, g| {
            (h ^ u32::from(*g)).wrapping_mul(0x0100_0193)
        });
        (0..6)
            .map(|i| (b'A' + ((h >> (i * 5)) % 26) as u8) as char)
            .collect()
    };
    let base = format!("{tag}+{}", font::NAME);
    w.object(
        type0,
        &format!(
            "<< /Type /Font /Subtype /Type0 /BaseFont /{base} /Encoding /Identity-H \
             /DescendantFonts [{cid} 0 R] /ToUnicode {cmap} 0 R >>"
        ),
    );
    let k = 1000.0 / upm;
    let mut widths = String::new();
    for g in &gids {
        let _ = write!(widths, "{g} [{}] ", num(f64::from(font::advance(*g)) * k));
    }
    w.object(
        cid,
        &format!(
            "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /{base} \
             /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> \
             /FontDescriptor {descriptor} 0 R /DW 0 /W [{}] /CIDToGIDMap /Identity >>",
            widths.trim_end()
        ),
    );
    let bb = metrics.bbox.map(|v| num(f64::from(v) * k));
    w.object(
        descriptor,
        &format!(
            "<< /Type /FontDescriptor /FontName /{base} /Flags 32 /FontBBox [{}] \
             /ItalicAngle 0 /Ascent {} /Descent {} /CapHeight {} /StemV 80 /FontFile2 {file} 0 R >>",
            bb.join(" "),
            num(f64::from(metrics.ascent) * k),
            num(f64::from(metrics.descent) * k),
            num(f64::from(metrics.cap_height) * k),
        ),
    );
    let font_bytes = font::subset(&gids)
        .ok_or_else(|| Error::InvalidArgument("the bundled font could not be subset".into()))?;
    w.stream(
        file,
        &format!(" /Length1 {}", font_bytes.len()),
        &font_bytes,
    );
    w.stream(cmap, "", to_unicode(&used).as_bytes());
    w.object(
        info,
        &format!(
            "<< /Title {} /Producer (Inkstead) /Creator (Inkstead) >>",
            utf16_hex(title.trim())
        ),
    );
    for ((page, contents), body) in page_ids.iter().zip(&pages) {
        w.object(
            *page,
            &format!(
                "<< /Type /Page /Parent {pages_id} 0 R /MediaBox [0 0 {} {}] \
                 /Resources << /Font << /F1 {type0} 0 R >> >> /Contents {contents} 0 R >>",
                num(PAGE_W),
                num(PAGE_H)
            ),
        );
        w.stream(*contents, "", body.as_bytes());
    }
    Ok(w.finish(catalog, info))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wraps_words_to_the_width() {
        let mut m = Measure::default();
        let lines = wrap(&mut m, "one two three four five six seven", 11.0, 80.0);
        assert!(lines.len() > 1);
        assert!(lines.iter().all(|l| m.width(l, 11.0) <= 80.0));
        assert_eq!(lines.join(" "), "one two three four five six seven");
        let ar = "الخلية هي أصغر وحدة في الحياة وكل الكائنات الحية مكونة من خلايا";
        let lines = wrap(&mut m, ar, 11.0, 120.0);
        assert!(lines.len() > 1);
        assert_eq!(lines.join(" "), ar);
    }
}
