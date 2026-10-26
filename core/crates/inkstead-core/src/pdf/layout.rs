// SPDX-License-Identifier: GPL-3.0-or-later

//! A plain text PDF from reader-view blocks (DOC-12, the core route): A4
//! pages, the standard Helvetica fonts, simple word wrapping. The apps
//! prefer their web view's print function, which keeps the page's own
//! fonts and images; this route is for when no web view printed the page.

use super::engine::{Engine, RawDoc, wide};
use crate::document::web::{Block, BlockKind};
use crate::error::{Error, Result};

const PAGE_W: f64 = 595.28;
const PAGE_H: f64 = 841.89;
const MARGIN: f64 = 56.0;

/// Helvetica advance widths for ASCII 32 to 126, in 1/1000 em (AFM).
const HELVETICA: [u16; 95] = [
    278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556,
    556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722, 667,
    611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667,
    667, 611, 278, 278, 278, 469, 556, 333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500,
    222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584,
];

fn char_width(c: char, size: f64, bold: bool) -> f64 {
    let base = match c as u32 {
        32..=126 => f64::from(HELVETICA[(c as u32 - 32) as usize]),
        _ => 556.0,
    };
    base * size / 1000.0 * if bold { 1.06 } else { 1.0 }
}

fn text_width(s: &str, size: f64, bold: bool) -> f64 {
    s.chars().map(|c| char_width(c, size, bold)).sum()
}

/// Breaks text into lines no wider than `width`.
fn wrap(text: &str, size: f64, bold: bool, width: f64) -> Vec<String> {
    let mut lines = Vec::new();
    let mut cur = String::new();
    for word in text.split_whitespace() {
        let candidate = if cur.is_empty() {
            word.to_owned()
        } else {
            format!("{cur} {word}")
        };
        if text_width(&candidate, size, bold) <= width || cur.is_empty() {
            cur = candidate;
            // A single word wider than the line is cut.
            while text_width(&cur, size, bold) > width && cur.chars().count() > 1 {
                let mut head = String::new();
                for c in cur.chars() {
                    if text_width(&format!("{head}{c}"), size, bold) > width {
                        break;
                    }
                    head.push(c);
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
    indent: f64,
    /// Space before this line.
    gap: f64,
}

fn lines_of(title: &str, blocks: &[Block]) -> Vec<Line> {
    let width = PAGE_W - 2.0 * MARGIN;
    let mut out = Vec::new();
    let mut push = |text: &str, size: f64, bold: bool, indent: f64, gap: f64| {
        for (i, l) in wrap(text, size, bold, width - indent)
            .into_iter()
            .enumerate()
        {
            out.push(Line {
                text: l,
                size,
                bold,
                indent,
                gap: if i == 0 { gap } else { 0.0 },
            });
        }
    };
    if !title.trim().is_empty() {
        push(title.trim(), 20.0, true, 0.0, 0.0);
    }
    for block in blocks {
        match block.kind {
            BlockKind::Heading(level) => {
                let size = match level {
                    1 => 17.0,
                    2 => 15.0,
                    3 => 13.0,
                    _ => 12.0,
                };
                push(&block.text, size, true, 0.0, 14.0);
            }
            BlockKind::Paragraph => push(&block.text, 11.0, false, 0.0, 8.0),
            BlockKind::ListItem => {
                push(&format!("\u{2022} {}", block.text), 11.0, false, 14.0, 4.0)
            }
            BlockKind::Quote => push(&block.text, 11.0, false, 20.0, 8.0),
            BlockKind::Meta => push(&block.text, 9.5, false, 0.0, 4.0),
        }
    }
    out
}

pub(crate) fn text_pdf(title: &str, blocks: &[Block]) -> Result<Vec<u8>> {
    let lines = lines_of(title, blocks);
    let engine = Engine::get()?;
    let g = engine.lock();
    let doc = RawDoc::create(&g)?;
    let b = g.b;
    // SAFETY: fonts, pages and objects belong to `doc` and are closed or
    // inserted before it is saved.
    unsafe {
        let regular = b.FPDFText_LoadStandardFont(doc.doc, "Helvetica");
        let bold = b.FPDFText_LoadStandardFont(doc.doc, "Helvetica-Bold");
        if regular.is_null() || bold.is_null() {
            return Err(Error::InvalidArgument(
                "PDFium has no standard fonts".into(),
            ));
        }
        let mut index = 0;
        let mut page = b.FPDFPage_New(doc.doc, index, PAGE_W, PAGE_H);
        let mut y = MARGIN;
        for line in &lines {
            let height = line.size * 1.4;
            if y + line.gap + height > PAGE_H - MARGIN && y > MARGIN {
                b.FPDFPage_GenerateContent(page);
                b.FPDF_ClosePage(page);
                index += 1;
                page = b.FPDFPage_New(doc.doc, index, PAGE_W, PAGE_H);
                y = MARGIN;
            } else {
                y += line.gap;
            }
            let font = if line.bold { bold } else { regular };
            let obj = b.FPDFPageObj_CreateTextObj(doc.doc, font, line.size as f32);
            let text = wide(&line.text);
            b.FPDFText_SetText(obj, text.as_ptr());
            b.FPDFPageObj_SetFillColor(obj, 26, 26, 26, 255);
            let baseline = PAGE_H - (y + line.size);
            b.FPDFPageObj_Transform(obj, 1.0, 0.0, 0.0, 1.0, MARGIN + line.indent, baseline);
            b.FPDFPage_InsertObject(page, obj);
            y += height;
        }
        b.FPDFPage_GenerateContent(page);
        b.FPDF_ClosePage(page);
        b.FPDFFont_Close(regular);
        b.FPDFFont_Close(bold);
    }
    let bytes = super::export::save(&g, &doc, 2)?;
    doc.close(&g);
    Ok(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wraps_words_to_the_width() {
        let lines = wrap("one two three four five six seven", 11.0, false, 80.0);
        assert!(lines.len() > 1);
        assert!(lines.iter().all(|l| text_width(l, 11.0, false) <= 80.0));
        assert_eq!(lines.join(" "), "one two three four five six seven");
    }
}
