// SPDX-License-Identifier: GPL-3.0-or-later

//! Headings found in the handwriting (PAG-11; flow 2, Pages A4: "Headings
//! found in your handwriting. Tap one to jump there.").
//!
//! The pages' recognized words (`p-<id>.text.json`) are read line by line.
//! A short line is a heading when it is written clearly larger than the
//! notebook's usual line, or when a straight stroke underlines it. The
//! largest headings are level 0, the others level 1. Nothing is stored:
//! the list follows the ink and its recognition.

use std::collections::{HashMap, HashSet};

use crate::doc::notebook::Notebook;
use crate::ids::PageId;
use crate::ink::inkj::InkjFile;
use crate::recognize::files::{self, Word};

/// A line is a heading when it is at least this much taller than the
/// notebook's usual line.
pub const SIZE_RATIO: f64 = 1.4;
/// Headings at least this share of the tallest heading are level 0.
const TOP_LEVEL_SHARE: f64 = 0.8;
/// At most this many words make a heading.
const MAX_WORDS: usize = 8;
/// Titles are cut after this many characters.
const MAX_CHARS: usize = 80;

/// A heading found in the handwriting.
#[derive(Clone, Debug, PartialEq)]
pub struct HandwritingHeading {
    pub page_id: PageId,
    /// Position of the page among the pages that are not deleted.
    pub page_index: u32,
    /// Top of the line, pt from the top of the page.
    pub y: f64,
    pub title: String,
    /// 0 for the largest headings, 1 for the others.
    pub level: u32,
}

/// A recognized line of a page.
#[derive(Clone, Debug)]
struct Line {
    page: usize,
    text: String,
    bbox: [f64; 4],
    /// Median word height, pt.
    height: f64,
    words: usize,
    strokes: HashSet<String>,
    underlined: bool,
}

fn median(values: &mut [f64]) -> Option<f64> {
    if values.is_empty() {
        return None;
    }
    values.sort_by(f64::total_cmp);
    let mid = values.len() / 2;
    Some(if values.len().is_multiple_of(2) {
        (values[mid - 1] + values[mid]) / 2.0
    } else {
        values[mid]
    })
}

/// The page's words as lines, in reading order.
fn lines_of(page: usize, words: &[Word]) -> Vec<Line> {
    let mut order: Vec<u32> = Vec::new();
    let mut by_line: HashMap<u32, Vec<&Word>> = HashMap::new();
    for w in words {
        if !by_line.contains_key(&w.line) {
            order.push(w.line);
        }
        by_line.entry(w.line).or_default().push(w);
    }
    order
        .into_iter()
        .filter_map(|n| {
            let ws = by_line.remove(&n)?;
            let text = ws
                .iter()
                .map(|w| w.text.trim())
                .filter(|t| !t.is_empty())
                .collect::<Vec<_>>()
                .join(" ");
            let mut heights: Vec<f64> = ws.iter().map(|w| w.bbox[3] - w.bbox[1]).collect();
            let height = median(&mut heights)?;
            let bbox = ws.iter().fold(ws[0].bbox, |b, w| {
                [
                    b[0].min(w.bbox[0]),
                    b[1].min(w.bbox[1]),
                    b[2].max(w.bbox[2]),
                    b[3].max(w.bbox[3]),
                ]
            });
            Some(Line {
                page,
                text,
                bbox,
                height,
                words: ws.len(),
                strokes: ws.iter().flat_map(|w| w.strokes.iter().cloned()).collect(),
                underlined: false,
            })
        })
        .collect()
}

/// Whether a stroke with box `b` underlines `line`: flat, under the line
/// (or touching its foot), and as wide as most of it.
fn underlines(b: &[f64; 4], line: &Line) -> bool {
    let (w, h) = (b[2] - b[0], b[3] - b[1]);
    let line_w = (line.bbox[2] - line.bbox[0]).max(1.0);
    let shared = b[2].min(line.bbox[2]) - b[0].max(line.bbox[0]);
    let flat = h <= (0.3 * line.height).max(4.0) && w >= 4.0 * h.max(1.0);
    let under =
        b[1] >= line.bbox[3] - 0.5 * line.height && b[1] <= line.bbox[3] + 0.8 * line.height;
    flat && under && shared >= 0.6 * line_w && w <= 1.6 * line_w + 20.0
}

/// Marks the lines of a page that a stroke underlines. Strokes that are
/// part of another line's words don't count.
fn mark_underlines(lines: &mut [Line], strokes: &[[f64; 4]], ids: &[String]) {
    for i in 0..lines.len() {
        let others: HashSet<&String> = lines
            .iter()
            .enumerate()
            .filter(|(j, _)| *j != i)
            .flat_map(|(_, l)| l.strokes.iter())
            .collect();
        lines[i].underlined = strokes
            .iter()
            .zip(ids)
            .any(|(b, id)| !others.contains(id) && underlines(b, &lines[i]));
    }
}

/// Whether a line's text can be a heading: a few words with a letter in
/// them, and not a sum.
fn heading_text(line: &Line) -> bool {
    line.words <= MAX_WORDS
        && line.text.chars().filter(|c| c.is_alphabetic()).count() >= 2
        && !line.text.contains('=')
}

fn title_of(text: &str) -> String {
    let t = text.trim();
    if t.chars().count() <= MAX_CHARS {
        return t.to_owned();
    }
    let cut: String = t.chars().take(MAX_CHARS).collect();
    format!("{}…", cut.trim_end())
}

/// The headings of `lines` (all pages), with `body` the usual line height.
fn headings(lines: &[Line]) -> Vec<(usize, f64, String, u32)> {
    let mut heights: Vec<f64> = lines.iter().map(|l| l.height).collect();
    let Some(body) = median(&mut heights) else {
        return Vec::new();
    };
    let big = |l: &Line| l.height >= SIZE_RATIO * body;
    // With every line the same size (a page of headings only) nothing is
    // larger than usual; only underlines count then.
    let found: Vec<&Line> = lines
        .iter()
        .filter(|l| heading_text(l) && (big(l) || l.underlined))
        .collect();
    let tallest = found
        .iter()
        .filter(|l| big(l))
        .map(|l| l.height)
        .fold(0.0, f64::max);
    found
        .into_iter()
        .map(|l| {
            let level = if tallest > 0.0 {
                u32::from(!(big(l) && l.height >= TOP_LEVEL_SHARE * tallest))
            } else {
                0
            };
            (l.page, l.bbox[1], title_of(&l.text), level)
        })
        .collect()
}

impl Notebook {
    /// Headings found in the recognized handwriting of the notebook's
    /// pages, in page order and from the top of each page. Pages that were
    /// never recognized give none.
    pub fn handwriting_headings(&self) -> Vec<HandwritingHeading> {
        let dir = self.dir();
        let pages = self.pages();
        let mut lines = Vec::new();
        for (i, entry) in pages.iter().enumerate() {
            let Ok(Some(text)) = files::read_text(&files::text_path(&dir, &entry.id)) else {
                continue;
            };
            let mut page_lines = lines_of(i, &text.words);
            if page_lines.is_empty() {
                continue;
            }
            let path = self.page_path(&entry.id);
            if let Ok(bytes) = crate::vault::files::read_file(&path)
                && let Ok(file) = InkjFile::parse(&bytes, &path)
            {
                let (boxes, ids): (Vec<[f64; 4]>, Vec<String>) = file
                    .strokes
                    .iter()
                    .filter_map(|s| s.bbox().map(|b| (b, s.id.to_string())))
                    .unzip();
                mark_underlines(&mut page_lines, &boxes, &ids);
            }
            lines.extend(page_lines);
        }
        headings(&lines)
            .into_iter()
            .map(|(page, y, title, level)| HandwritingHeading {
                page_id: pages[page].id.clone(),
                page_index: page as u32,
                y: (y * 100.0).round() / 100.0,
                title,
                level,
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn word(text: &str, line: u32, bbox: [f64; 4], strokes: &[&str]) -> Word {
        Word {
            text: text.into(),
            alt: Vec::new(),
            conf: 0.9,
            bbox,
            line,
            strokes: strokes.iter().map(|s| (*s).to_owned()).collect(),
        }
    }

    /// A line of `n` words, `h` pt tall, at `y`.
    fn line(words: &mut Vec<Word>, text: &str, n: u32, y: f64, h: f64) {
        for (i, t) in text.split(' ').enumerate() {
            let x = 80.0 + 60.0 * i as f64;
            words.push(word(t, n, [x, y, x + 50.0, y + h], &[&format!("s{n}-{i}")]));
        }
    }

    #[test]
    fn big_lines_are_headings_and_levels_follow_size() {
        let mut words = Vec::new();
        line(&mut words, "Lab 4: the pendulum", 0, 60.0, 30.0);
        line(&mut words, "Goal: find g from the period", 1, 110.0, 12.0);
        line(&mut words, "Next time", 2, 160.0, 19.0);
        line(
            &mut words,
            "measure each length three times",
            3,
            190.0,
            12.0,
        );
        line(&mut words, "plot T squared against L", 4, 215.0, 12.0);
        let found = headings(&lines_of(0, &words));
        let titles: Vec<(&str, u32)> = found.iter().map(|h| (h.2.as_str(), h.3)).collect();
        assert_eq!(titles, vec![("Lab 4: the pendulum", 0), ("Next time", 1)]);
        assert_eq!(found[0].1, 60.0);
    }

    #[test]
    fn sums_long_lines_and_marks_are_not_headings() {
        let mut words = Vec::new();
        line(&mut words, "T = 1.79 s", 0, 60.0, 30.0);
        line(&mut words, "a b c d e f g h i j", 1, 110.0, 30.0);
        line(&mut words, "~ ~", 2, 160.0, 30.0);
        line(&mut words, "plain text here", 3, 200.0, 12.0);
        line(&mut words, "more plain text", 4, 230.0, 12.0);
        line(&mut words, "and more", 5, 260.0, 12.0);
        assert!(headings(&lines_of(0, &words)).is_empty());
    }

    #[test]
    fn an_underlined_line_is_a_heading() {
        let mut words = Vec::new();
        line(&mut words, "Results", 0, 60.0, 12.0);
        line(&mut words, "the spring stretched", 1, 90.0, 12.0);
        line(&mut words, "by two centimeters", 2, 115.0, 12.0);
        let mut lines = lines_of(0, &words);
        // A flat stroke under "Results" (80..130), one through line 2's words.
        let boxes = [[78.0, 74.0, 134.0, 76.0], [80.0, 120.0, 300.0, 122.0]];
        let ids = ["u1".to_owned(), "s2-0".to_owned()];
        mark_underlines(&mut lines, &boxes, &ids);
        assert!(lines[0].underlined);
        assert!(!lines[1].underlined);
        assert!(!lines[2].underlined);
        let found = headings(&lines);
        assert_eq!(found.len(), 1);
        assert_eq!((found[0].2.as_str(), found[0].3), ("Results", 0));
    }

    #[test]
    fn long_titles_are_cut() {
        let long = "x".repeat(100);
        assert_eq!(title_of(&long).chars().count(), MAX_CHARS + 1);
        assert!(title_of(&long).ends_with('…'));
    }

    #[test]
    fn notebook_reads_text_files_of_its_pages() {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Physics lab").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let first = book.pages()[0].id.clone();
        let second = book.insert_page(1, "lined").unwrap().id;
        let engine = crate::recognize::EngineInfo {
            id: "test".into(),
            version: "1".into(),
            input: crate::recognize::InputKind::Ink,
        };
        let write = |page: &PageId, words: Vec<Word>| {
            let mut file = files::TextFile::new(&engine, &["en".to_owned()], "h".into());
            file.words = words;
            files::write_text(&files::text_path(&book.dir(), page), &file).unwrap();
        };
        let mut a = Vec::new();
        line(&mut a, "Lab 3: springs", 0, 60.0, 28.0);
        line(&mut a, "the spring stretched by", 1, 110.0, 12.0);
        line(&mut a, "two centimeters at most", 2, 135.0, 12.0);
        write(&first, a);
        let mut b = Vec::new();
        line(&mut b, "a weight of one newton", 0, 60.0, 12.0);
        line(&mut b, "Lab 4: the pendulum", 1, 300.0, 29.0);
        write(&second, b);
        let found = book.handwriting_headings();
        let got: Vec<(u32, &str, f64)> = found
            .iter()
            .map(|h| (h.page_index, h.title.as_str(), h.y))
            .collect();
        assert_eq!(
            got,
            vec![
                (0, "Lab 3: springs", 60.0),
                (1, "Lab 4: the pendulum", 300.0)
            ]
        );
        assert_eq!(found[1].page_id, second);
    }
}
