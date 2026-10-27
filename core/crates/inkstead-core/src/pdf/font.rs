// SPDX-License-Identifier: GPL-3.0-or-later

//! The app's reading font, Inkstead Text (Literata with the Arabic of
//! Markazi Text, SIL OFL 1.1, see `assets/fonts/`), for PDFs the core writes
//! itself: shaping through rustybuzz, the bidirectional algorithm through
//! unicode-bidi, and a TrueType subset to embed.

use std::collections::{BTreeMap, BTreeSet};
use std::ops::Range;
use std::sync::OnceLock;

use rustybuzz::{BufferClusterLevel, Direction, Face, UnicodeBuffer};
use unicode_bidi::{BidiInfo, Level};

/// Inkstead Text Regular, the same file the apps bundle.
static REGULAR: &[u8] = include_bytes!("../../assets/fonts/InksteadText-Regular.ttf");

/// PostScript name of the embedded font.
pub(crate) const NAME: &str = "InksteadText-Regular";

pub(crate) fn face() -> &'static Face<'static> {
    static FACE: OnceLock<Face<'static>> = OnceLock::new();
    FACE.get_or_init(|| Face::from_slice(REGULAR, 0).expect("the bundled font parses"))
}

/// One glyph placed on a line, in font units from the line's start.
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct Placed {
    pub gid: u16,
    pub x: i32,
    pub y: i32,
    /// The characters this glyph stands for (for `/ToUnicode`); empty for
    /// the second and later glyphs of one cluster.
    pub text: String,
    /// The bidi run (counted in visual order within the line).
    pub run: usize,
    pub rtl: bool,
    /// Byte offset in the line of the cluster this glyph belongs to.
    pub at: usize,
}

/// Shapes `text` as one run.
fn shape_run(text: &str, rtl: bool) -> (Vec<Placed>, i32) {
    let face = face();
    let mut buf = UnicodeBuffer::new();
    buf.push_str(text);
    buf.set_cluster_level(BufferClusterLevel::Characters);
    buf.guess_segment_properties();
    buf.set_direction(if rtl {
        Direction::RightToLeft
    } else {
        Direction::LeftToRight
    });
    let out = rustybuzz::shape(face, &[], buf);
    let infos = out.glyph_infos();
    let positions = out.glyph_positions();
    // Cluster starts, to find the text of each cluster.
    let mut starts: Vec<usize> = infos.iter().map(|i| i.cluster as usize).collect();
    starts.push(text.len());
    starts.sort_unstable();
    starts.dedup();
    let end_of = |start: usize| {
        starts
            .iter()
            .copied()
            .find(|s| *s > start)
            .unwrap_or(text.len())
    };
    let mut seen = BTreeSet::new();
    let mut pen = 0;
    let mut placed = Vec::with_capacity(infos.len());
    for (info, pos) in infos.iter().zip(positions) {
        let start = info.cluster as usize;
        let chars = if seen.insert(start) {
            text.get(start..end_of(start)).unwrap_or("").to_owned()
        } else {
            String::new()
        };
        placed.push(Placed {
            gid: info.glyph_id as u16,
            x: pen + pos.x_offset,
            y: pos.y_offset,
            text: chars,
            run: 0,
            rtl,
            at: start,
        });
        pen += pos.x_advance;
    }
    (placed, pen)
}

/// The width of `text` in font units, shaped as one run.
pub(crate) fn width(text: &str) -> i32 {
    let rtl = text.chars().any(is_rtl_char);
    shape_run(text, rtl).1
}

fn is_rtl_char(c: char) -> bool {
    matches!(c as u32, 0x0590..=0x08FF | 0xFB1D..=0xFDFF | 0xFE70..=0xFEFF)
}

/// The paragraph level of `text`: right to left when its first strong
/// character is.
pub(crate) fn paragraph_rtl(text: &str) -> bool {
    let info = BidiInfo::new(text, None);
    info.paragraphs.first().is_some_and(|p| p.level.is_rtl())
}

/// Lays out one line (logical order) in visual order: the bidi runs left
/// to right, each shaped in its direction. Returns the glyphs and the
/// width, in font units.
pub(crate) fn shape_line(text: &str, rtl: bool) -> (Vec<Placed>, i32) {
    if text.is_empty() {
        return (Vec::new(), 0);
    }
    let level = if rtl { Level::rtl() } else { Level::ltr() };
    let info = BidiInfo::new(text, Some(level));
    let mut placed = Vec::new();
    let mut pen = 0;
    for para in &info.paragraphs {
        let (levels, runs): (Vec<Level>, Vec<Range<usize>>) =
            info.visual_runs(para, para.range.clone());
        for run in runs {
            let run_rtl = levels[run.start].is_rtl();
            let (glyphs, w) = shape_run(&text[run.clone()], run_rtl);
            let index = placed.last().map_or(0, |g: &Placed| g.run + 1);
            placed.extend(glyphs.into_iter().map(|mut g| {
                g.x += pen;
                g.run = index;
                g.at += run.start;
                g
            }));
            pen += w;
        }
    }
    (placed, pen)
}

/// What the PDF needs to know about the font.
pub(crate) struct Metrics {
    pub units_per_em: f64,
    pub ascent: i16,
    pub descent: i16,
    pub cap_height: i16,
    pub bbox: [i16; 4],
}

pub(crate) fn metrics() -> Metrics {
    let f = face();
    let b = f.global_bounding_box();
    Metrics {
        units_per_em: f64::from(f.units_per_em()),
        ascent: f.ascender(),
        descent: f.descender(),
        cap_height: f.capital_height().unwrap_or(f.ascender()),
        bbox: [b.x_min, b.y_min, b.x_max, b.y_max],
    }
}

/// The advance width of a glyph in font units.
pub(crate) fn advance(gid: u16) -> u16 {
    face()
        .glyph_hor_advance(rustybuzz::ttf_parser::GlyphId(gid))
        .unwrap_or(0)
}

// --- Subsetting ---

fn be16(d: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_be_bytes(d.get(at..at + 2)?.try_into().ok()?))
}

fn be32(d: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_be_bytes(d.get(at..at + 4)?.try_into().ok()?))
}

/// The font's tables by tag.
fn tables(font: &[u8]) -> Option<BTreeMap<[u8; 4], &[u8]>> {
    let count = be16(font, 4)? as usize;
    let mut out = BTreeMap::new();
    for i in 0..count {
        let rec = 12 + i * 16;
        let tag: [u8; 4] = font.get(rec..rec + 4)?.try_into().ok()?;
        let offset = be32(font, rec + 8)? as usize;
        let len = be32(font, rec + 12)? as usize;
        out.insert(tag, font.get(offset..offset + len)?);
    }
    Some(out)
}

fn checksum(data: &[u8]) -> u32 {
    let mut sum = 0u32;
    for chunk in data.chunks(4) {
        let mut word = [0u8; 4];
        word[..chunk.len()].copy_from_slice(chunk);
        sum = sum.wrapping_add(u32::from_be_bytes(word));
    }
    sum
}

/// A TrueType font with only the glyphs in `used` (plus `.notdef` and the
/// components of composite glyphs). Glyph ids stay the same, so the PDF
/// can use `/CIDToGIDMap /Identity`; the other glyphs are left empty.
/// Layout tables, `cmap`, `name` and `post` are dropped (not needed for an
/// embedded CID font).
pub(crate) fn subset(used: &BTreeSet<u16>) -> Option<Vec<u8>> {
    let t = tables(REGULAR)?;
    let head = *t.get(b"head")?;
    let long_loca = be16(head, 50)? == 1;
    let loca = *t.get(b"loca")?;
    let glyf = *t.get(b"glyf")?;
    let glyph_count = be16(t.get(b"maxp")?, 4)? as usize;
    let range = |gid: usize| -> Option<Range<usize>> {
        let (a, b) = if long_loca {
            (
                be32(loca, gid * 4)? as usize,
                be32(loca, gid * 4 + 4)? as usize,
            )
        } else {
            (
                be16(loca, gid * 2)? as usize * 2,
                be16(loca, gid * 2 + 2)? as usize * 2,
            )
        };
        (a <= b && b <= glyf.len()).then_some(a..b)
    };
    // Close over composite components.
    let mut keep: BTreeSet<u16> = used
        .iter()
        .copied()
        .filter(|g| (*g as usize) < glyph_count)
        .collect();
    keep.insert(0);
    let mut todo: Vec<u16> = keep.iter().copied().collect();
    while let Some(gid) = todo.pop() {
        let Some(r) = range(gid as usize) else {
            continue;
        };
        let g = &glyf[r];
        if g.len() < 10 || (be16(g, 0)? as i16) >= 0 {
            continue;
        }
        let mut at = 10;
        while let (Some(flags), Some(component)) = (be16(g, at), be16(g, at + 2)) {
            if keep.insert(component) {
                todo.push(component);
            }
            at += 4 + if flags & 1 != 0 { 4 } else { 2 };
            if flags & 0x8 != 0 {
                at += 2;
            } else if flags & 0x40 != 0 {
                at += 4;
            } else if flags & 0x80 != 0 {
                at += 8;
            }
            if flags & 0x20 == 0 {
                break;
            }
        }
    }
    let mut new_glyf = Vec::new();
    let mut new_loca = Vec::with_capacity((glyph_count + 1) * 4);
    for gid in 0..glyph_count {
        new_loca.extend_from_slice(&(new_glyf.len() as u32).to_be_bytes());
        if keep.contains(&(gid as u16))
            && let Some(r) = range(gid)
        {
            new_glyf.extend_from_slice(&glyf[r]);
            while new_glyf.len() % 4 != 0 {
                new_glyf.push(0);
            }
        }
    }
    new_loca.extend_from_slice(&(new_glyf.len() as u32).to_be_bytes());
    let mut new_head = head.to_vec();
    new_head[8..12].copy_from_slice(&[0; 4]);
    new_head[50..52].copy_from_slice(&1u16.to_be_bytes());

    let mut out_tables: Vec<([u8; 4], Vec<u8>)> = Vec::new();
    for (tag, data) in &t {
        let data = match tag {
            b"head" => new_head.clone(),
            b"loca" => new_loca.clone(),
            b"glyf" => new_glyf.clone(),
            b"hhea" | b"maxp" | b"hmtx" | b"cvt " | b"fpgm" | b"prep" | b"OS/2" => data.to_vec(),
            _ => continue,
        };
        out_tables.push((*tag, data));
    }
    let n = out_tables.len() as u16;
    let mut pow = 1u16;
    let mut log = 0u16;
    while pow * 2 <= n {
        pow *= 2;
        log += 1;
    }
    let mut out = Vec::new();
    out.extend_from_slice(&0x0001_0000u32.to_be_bytes());
    out.extend_from_slice(&n.to_be_bytes());
    out.extend_from_slice(&(pow * 16).to_be_bytes());
    out.extend_from_slice(&log.to_be_bytes());
    out.extend_from_slice(&(n * 16 - pow * 16).to_be_bytes());
    let mut offset = 12 + 16 * out_tables.len();
    let mut head_at = 0;
    for (tag, data) in &out_tables {
        if tag == b"head" {
            head_at = offset;
        }
        out.extend_from_slice(tag);
        out.extend_from_slice(&checksum(data).to_be_bytes());
        out.extend_from_slice(&(offset as u32).to_be_bytes());
        out.extend_from_slice(&(data.len() as u32).to_be_bytes());
        offset += data.len().div_ceil(4) * 4;
    }
    for (_, data) in &out_tables {
        out.extend_from_slice(data);
        while out.len() % 4 != 0 {
            out.push(0);
        }
    }
    let adjust = 0xB1B0_AFBAu32.wrapping_sub(checksum(&out));
    out[head_at + 8..head_at + 12].copy_from_slice(&adjust.to_be_bytes());
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shapes_arabic_with_joined_forms() {
        // "كتاب": four letters; the joined forms are other glyphs than the
        // isolated letters.
        let (joined, _) = shape_line("كتاب", true);
        let isolated: Vec<u16> = "كتاب"
            .chars()
            .map(|c| shape_run(&c.to_string(), true).0[0].gid)
            .collect();
        let gids: Vec<u16> = joined.iter().map(|g| g.gid).collect();
        assert!(gids.iter().all(|g| *g != 0), "{gids:?}");
        assert_ne!(gids.iter().rev().copied().collect::<Vec<_>>(), isolated);
        // Visual order: the first letter (kaf) is drawn last, on the right.
        assert_eq!(joined.last().unwrap().text, "ك");
        // Lam alef is one glyph standing for two characters.
        let (la, _) = shape_line("لا", true);
        assert_eq!(la.len(), 1);
        assert_eq!(la[0].text, "لا");
    }

    #[test]
    fn mixed_line_keeps_runs_in_visual_order() {
        let (glyphs, w) = shape_line("Cell خلية", false);
        assert!(w > 0);
        let text: String = glyphs.iter().map(|g| g.text.as_str()).collect();
        // Latin first (left), then the Arabic word drawn right to left.
        assert!(text.starts_with("Cell "), "{text}");
        assert_eq!(glyphs.last().unwrap().text, "خ");
    }

    #[test]
    fn subset_is_a_smaller_font_with_the_same_glyph_ids() {
        let (glyphs, _) = shape_line("Hello مرحبا", false);
        let used: BTreeSet<u16> = glyphs.iter().map(|g| g.gid).collect();
        let sub = subset(&used).unwrap();
        assert!(sub.len() < REGULAR.len() / 4, "{}", sub.len());
        let face = rustybuzz::ttf_parser::Face::parse(&sub, 0).unwrap();
        assert_eq!(face.number_of_glyphs(), super::face().number_of_glyphs());
        for g in &used {
            let id = rustybuzz::ttf_parser::GlyphId(*g);
            assert_eq!(
                face.glyph_bounding_box(id),
                super::face().glyph_bounding_box(id)
            );
        }
        assert_eq!(checksum(&sub), 0xB1B0_AFBA);
    }
}
