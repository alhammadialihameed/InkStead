// SPDX-License-Identifier: GPL-3.0-or-later

//! Source ranges for Live tables. Comrak alone decides whether there is a table,
//! its extent and alignment. The editor also needs source cells that GFM drops
//! from long rows, and must never edit the synthetic padding on short rows.

use super::{Lines, parse_body};
use crate::merge::Edit;
use crate::text::utf16_to_byte;
use comrak::Arena;
use comrak::nodes::NodeValue;
pub use comrak::nodes::TableAlignment;
use std::ops::Range;

/// All offsets are absolute, half-open UTF-16 ranges, just like MdSpan.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Cell {
    pub start: u32,
    pub end: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Row {
    pub start: u32,
    pub end: u32,
    pub header: bool,
    /// Only actual source cells. Includes extras and excludes implicit padding.
    pub cells: Vec<Cell>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Table {
    pub start: u32,
    pub end: u32,
    pub alignments: Vec<TableAlignment>,
    /// The delimiter is part of the table range but is not a data row.
    pub rows: Vec<Row>,
    /// False for nested, ragged or ambiguous tables. Leave these in source mode.
    pub safe_to_draw: bool,
}

// Comrak consumes backslash escapes before splitting cells, even in a code span.
// Keep escaped bytes in the ranges. An empty cell has an insertion point.
fn cells(line: &str) -> Vec<Range<usize>> {
    let mut ranges = Vec::new();
    let mut start = usize::from(line.starts_with('|'));

    let mut push = |from: usize, to: usize| {
        let raw = &line[from..to];
        let trimmed = raw.trim_start_matches([' ', '\t', '\x0b', '\x0c']);
        let left = to - trimmed.len();
        ranges.push(left..left + trimmed.trim_end_matches([' ', '\t', '\x0b', '\x0c']).len());
    };
    for (i, b) in line.bytes().enumerate().skip(start) {
        // Comrak's scanner takes the longest cell match. Even a run of
        // two backslashes can consume the pipe via the last backslash.
        if b == b'|' && (i == 0 || line.as_bytes()[i - 1] != b'\\') {
            push(start, i);
            start = i + 1;
        }
    }
    if start < line.len()
        && !line[start..]
            .trim_matches([' ', '\t', '\x0b', '\x0c'])
            .is_empty()
    {
        push(start, line.len());
    }
    ranges
}

/// An isolated paragraph cannot start or end a GFM table in another paragraph.
/// Only use this shortcut for flat notes. Containers, fences, YAML, HTML,
/// definitions and other block openers use one full document parse.
fn flat_blocks(text: &str) -> Option<Vec<Range<usize>>> {
    let mut blocks = Vec::new();
    let mut start = 0;
    let mut offset = 0;
    let mut candidate = false;
    for raw in text.split_inclusive('\n') {
        let line = raw.trim_end_matches(['\n', '\r']);
        if line.is_empty() {
            if candidate {
                blocks.push(start..offset);
            }
            start = offset + raw.len();
            candidate = false;
        } else {
            let first = line.as_bytes()[0];
            match first {
                b'|' | b':' | b'-' => {
                    // A standalone dash can open a list and --- can open front matter.
                    if first == b'-'
                        && (line.starts_with("- ")
                            || line.starts_with("-\t")
                            || line == "-"
                            || line == "---")
                    {
                        return None;
                    }
                    candidate = true;
                }
                b'0'..=b'9'
                    if !line
                        .trim_start_matches(|c: char| c.is_ascii_digit())
                        .starts_with(['.', ')']) => {}
                b'#' | b'a'..=b'z' | b'A'..=b'Z' => {}
                128..=255 if !line.starts_with('\u{feff}') => {}
                _ => return None,
            }
        }
        offset += raw.len();
    }
    if candidate {
        blocks.push(start..offset);
    }
    Some(blocks)
}

/// Parse a note snapshot. CRLF counts as two code units. A bare CR is a line
/// boundary in CommonMark as well, so normalize it without moving any bytes.
pub fn tables(text: &str) -> Vec<Table> {
    let normalized;
    let text = if text
        .match_indices('\r')
        .any(|(i, _)| text.as_bytes().get(i + 1) != Some(&b'\n'))
    {
        normalized = text
            .char_indices()
            .map(|(i, c)| {
                if c == '\r' && text.as_bytes().get(i + 1) != Some(&b'\n') {
                    '\n'
                } else {
                    c
                }
            })
            .collect::<String>();
        &normalized
    } else {
        text
    };
    let mut out = Vec::new();
    if let Some(blocks) = flat_blocks(text) {
        let mut previous = 0;
        let mut base = 0;
        for block in blocks {
            base += text[previous..block.start].encode_utf16().count() as u32;
            previous = block.start;
            collect(&text[block], base, &mut out);
        }
    } else {
        collect(text, 0, &mut out);
    }
    out
}

fn collect(text: &str, base: u32, out: &mut Vec<Table>) {
    let arena = Arena::new();
    let (body, root) = parse_body(&arena, text);
    let base = base + text[..body].encode_utf16().count() as u32;
    let text = &text[body..];
    let lines = Lines::new(text);
    let mut prev = 0;
    let mut units = base;
    for node in root.descendants() {
        let data = node.data();
        let NodeValue::Table(meta) = &data.value else {
            continue;
        };
        let mut safe = node.parent().is_some_and(|p| std::ptr::eq(p, root));
        let mut rows = Vec::with_capacity(meta.num_rows);
        for row in node.children() {
            let row_data = row.data();
            let NodeValue::TableRow(header) = row_data.value else {
                continue;
            };
            let pos = row_data.sourcepos.start;
            let number = pos.line.saturating_sub(1);
            let line_start = lines.line_start(number);
            let line = lines.line_text(number);
            let Some(source) = line.get(pos.column.saturating_sub(1)..) else {
                safe = false;
                continue;
            };
            let from = line_start + line.len() - source.len();
            if from < prev {
                safe = false;
                continue;
            }
            units += text[prev..from].encode_utf16().count() as u32;
            let start = units;
            let ranges = cells(source);
            safe &= ranges.len() == meta.num_columns && !source.contains(['\0', '\t']);
            let mut last = 0;
            let mut actual = Vec::with_capacity(ranges.len());
            let mut parsed = row.children();
            for range in ranges {
                let cell = parsed.next();
                // Refuse ambiguous inline code (a raw pipe splits it into separate
                // GFM cells) or coordinates that disagree with the parser.
                let content = &source[range.clone()];
                if let Some(c) = cell {
                    if content.contains('`') {
                        let code = c
                            .descendants()
                            .any(|d| matches!(d.data().value, NodeValue::Code(_)));
                        let raw = c.descendants().any(
                            |d| matches!(&d.data().value, NodeValue::Text(t) if t.contains('`')),
                        );
                        safe &= code && !raw;
                    }
                    let bounds = lines.range(c.data().sourcepos);
                    safe &= range.is_empty()
                        || (bounds.start <= from + range.start && bounds.end >= from + range.end);
                } else {
                    safe = false;
                }
                units += source[last..range.start].encode_utf16().count() as u32;
                let left = units;
                units += content.encode_utf16().count() as u32;
                actual.push(Cell {
                    start: left,
                    end: units,
                });
                last = range.end;
            }
            units += source[last..].encode_utf16().count() as u32;
            prev = line_start + line.len();
            rows.push(Row {
                start,
                end: units,
                header,
                cells: actual,
            });
        }
        let Some(header) = rows.first() else { continue };
        let end_line = data.sourcepos.end.line.saturating_sub(1);
        let end = lines.line_start(end_line) + lines.line_text(end_line).len();
        let end = units + text[prev..end.max(prev)].encode_utf16().count() as u32;
        out.push(Table {
            start: header.start,
            end,
            safe_to_draw: safe && header.header && rows.len() == meta.num_rows,
            alignments: meta.alignments.clone(),
            rows,
        });
    }
}

/// Replace the content of a cell in this exact snapshot. Use the start and
/// end from a safe table. Never replace a separator or another row by mistake.
pub fn cell_patch(text: &str, start: u32, end: u32, value: &str) -> Option<Edit> {
    let before = tables(text);
    let table = before.iter().find(|table| {
        table.safe_to_draw
            && table
                .rows
                .iter()
                .any(|r| r.cells.iter().any(|c| c.start == start && c.end == end))
    })?;
    let mut replacement = String::new();
    let mut chars = value.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '\\' => replacement.push_str("\\\\"),
            '|' => replacement.push_str("\\|"),
            '\r' | '\n' => {
                if c == '\r' && chars.peek() == Some(&'\n') {
                    chars.next();
                }
                replacement.push_str("&#10;");
            }
            '\0' => return None,
            _ => replacement.push(c),
        }
    }
    let from = utf16_to_byte(text, start)?;
    let to = utf16_to_byte(text, end)?;
    // A final backslash would swallow an immediately adjacent separator.
    if value.ends_with('\\') && text[to..].starts_with('|') {
        replacement.truncate(replacement.len() - 2);
        replacement.push_str("&#92;");
    }
    // Clearing an edge cell without an outer pipe would drop that column.
    // Supply the missing boundary entirely inside the old content range.
    if value.is_empty() {
        if table.rows.iter().any(|r| r.start == start) {
            replacement.push('|');
        }
        let tail = text[to..].trim_start_matches([' ', '\t']);
        if tail.is_empty() || tail.starts_with(['\r', '\n']) {
            replacement.push('|');
        }
    }
    let mut updated = text.to_owned();
    updated.replace_range(from..to, &replacement);
    // The new content could start a different block. Verify the grid.
    let after = tables(&updated);
    let next = after.iter().find(|t| t.start == table.start)?;
    let delta = replacement.encode_utf16().count() as i64 - i64::from(end - start);
    (next.safe_to_draw
        && next.alignments == table.alignments
        && next.rows.len() == table.rows.len()
        && i64::from(next.end) == i64::from(table.end) + delta)
        .then_some((start, end - start, replacement))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::merge::apply;
    use TableAlignment::{Center, Left, None as DefaultAlignment, Right};

    fn slice(text: &str, start: u32, end: u32) -> &str {
        &text[utf16_to_byte(text, start).unwrap()..utf16_to_byte(text, end).unwrap()]
    }

    fn contents<'a>(text: &'a str, row: &Row) -> Vec<&'a str> {
        row.cells
            .iter()
            .map(|c| slice(text, c.start, c.end))
            .collect()
    }

    #[test]
    fn source_ranges_are_utf16_and_exclude_padding_and_crlf() {
        let text = "مرحبا 🌱\r\n\r\n| اسم | قيمة | City | Note |\r\n| :-- | --: | :-: | --- |\r\n| 🌊 | ٤٢ | بيروت | x\\|y |\r\n\r\nEnd";
        let result = tables(text);
        let t = &result[0];
        assert_eq!(result.len(), 1);
        assert!(t.safe_to_draw);
        assert_eq!(t.alignments, [Left, Right, Center, DefaultAlignment]);
        assert_eq!(
            slice(text, t.start, t.end),
            text.split("\r\n\r\n").nth(1).unwrap()
        );
        assert_eq!(t.rows.len(), 2);
        assert!(t.rows[0].header);
        assert!(!t.rows[1].header);
        assert_eq!(contents(text, &t.rows[0]), ["اسم", "قيمة", "City", "Note"]);
        assert_eq!(contents(text, &t.rows[1]), ["🌊", "٤٢", "بيروت", "x\\|y"]);
        assert_eq!(
            slice(text, t.rows[1].start, t.rows[1].end),
            "| 🌊 | ٤٢ | بيروت | x\\|y |"
        );
        let span = super::super::spans::spans(text)
            .into_iter()
            .find(|s| s.kind == crate::MdSpanKind::Table)
            .unwrap();
        assert_eq!((t.start, t.end), (span.start, span.end));
    }

    #[test]
    fn gfm_code_and_even_and_odd_backslashes() {
        let text = "A | B\n--|--\n`a\\|b` | c\na\\\\|b | c\na\\\\\\|b | c";
        let t = &tables(text)[0];
        assert!(t.safe_to_draw);
        assert_eq!(contents(text, &t.rows[1]), ["`a\\|b`", "c"]);
        assert_eq!(contents(text, &t.rows[2]), [r"a\\|b", "c"]);
        assert_eq!(contents(text, &t.rows[3]), [r"a\\\|b", "c"]);
        let compact = "A|B\n-| -\nx|y";
        let c = &tables(compact)[0].rows[1].cells[0];
        let edit = cell_patch(compact, c.start, c.end, "\\").unwrap();
        assert_eq!(apply(compact, &[edit]), "A|B\n-| -\n&#92;|y");
        // GFM splits a raw pipe even inside backticks. Do not silently hide either half.
        let raw = "A|B\n-| -\n`one|two`";
        let t = &tables(raw)[0];
        assert!(!t.safe_to_draw);
        assert_eq!(contents(raw, &t.rows[1]), ["`one", "two`"]);
    }

    #[test]
    fn nested_and_ragged_tables_keep_real_source_cells() {
        for text in [
            "> A | B\n> -- | --\n> α | 😀",
            "- A | B\n  -- | --\n  α | 😀",
        ] {
            let t = &tables(text)[0];
            assert!(!t.safe_to_draw);
            assert_eq!(contents(text, &t.rows[0]), ["A", "B"]);
            assert_eq!(contents(text, &t.rows[1]), ["α", "😀"]);
            let cell = &t.rows[0].cells[0];
            assert!(cell_patch(text, cell.start, cell.end, "change").is_none());
        }
        let text = "| A | B |\n|---|---|\n| one |\n| 1 | 2 | 3 |";
        let t = &tables(text)[0];
        assert!(!t.safe_to_draw);
        assert_eq!(contents(text, &t.rows[1]), ["one"]);
        assert_eq!(contents(text, &t.rows[2]), ["1", "2", "3"]);
    }

    #[test]
    fn no_false_tables_in_fences_front_matter_or_html() {
        let table = "| A | B |\n|---|---|\n| x | y |";
        for text in [
            format!("---\n{table}\n---\nAfter"),
            format!("---\n{table}\n...\nAfter"),
            format!("```md\n{table}\n```"),
            format!("~~~\n\n{table}\n\n~~~"),
            format!("<!--\n\n{table}\n\n-->"),
            format!("    {}", table.replace('\n', "\n    ")),
        ] {
            assert!(tables(&text).is_empty(), "{text}");
        }
    }

    #[test]
    fn header_only_and_empty_cells_do_not_absorb_separators() {
        let text = "A | B\n---|---\n\n| C | D |\n|---|---|\n|   ||\n";
        let found = tables(text);
        assert_eq!(found.len(), 2);
        assert_eq!(found[0].rows.len(), 1);
        assert_eq!(slice(text, found[0].start, found[0].end), "A | B\n---|---");
        assert_eq!(contents(text, &found[1].rows[1]), ["", ""]);
        assert!(found[1].safe_to_draw);
        let c = &found[1].rows[1].cells[1];
        let edit = cell_patch(text, c.start, c.end, "X").unwrap();
        assert_eq!(apply(text, &[edit]), text.replace("||", "|X|"));
        assert!(cell_patch(text, 0, 3, "oops").is_none());
        assert!(cell_patch(text, 2, 1, "oops").is_none());
    }

    #[test]
    fn clearing_an_edge_cell_preserves_missing_outer_pipe_tables() {
        let text = "A | B\n--|--\nleft | right  \r\n";
        let t = &tables(text)[0];
        for (c, expected) in t.rows[1].cells.iter().zip(["| | right  ", "left | |  "]) {
            let edit = cell_patch(text, c.start, c.end, "").unwrap();
            assert_eq!(
                apply(text, &[edit]),
                text.replace("left | right  ", expected)
            );
        }
    }

    #[test]
    fn fast_path_matches_a_full_comrak_parse() {
        for prefix in [
            "",
            "Hello\n",
            "مقال 🌹\n\n",
            "## Title\n\n",
            "---\nname: Deck\n---\n",
            "~~~\n\n",
            "1. item\n\n",
        ] {
            for table in [
                "| A | B |\n|--|--|\n| 1 | 2 |",
                "C|D\n:-|-:\n3|4",
                "A\n:--:\nB",
                "a\n---\nb",
                "---\nA | B\n--|--\n---",
            ] {
                for nl in ["\n", "\r\n"] {
                    let text = format!("{prefix}{table}\n\nmore\n\n{table}\n").replace('\n', nl);
                    let mut full = Vec::new();
                    collect(&text, 0, &mut full);
                    assert_eq!(tables(&text), full, "{text}");
                }
            }
        }
    }

    #[test]
    fn cell_patch_round_trip_preserves_every_other_byte() {
        // Exhaust the product of adjacent escapes, line endings and Unicode
        // characters. A single random example rarely exercises backslash parity.
        let pieces = ["", "a", "|", "\\", "\n", "\r", "\r\n", "😀", "نص", "**"];
        for nl in ["\n", "\r\n"] {
            let text =
                "😀\n\n| Key | Value |\n| :-- | --: |\n| a | old |\n\nنهاية".replace('\n', nl);
            let before = &tables(&text)[0];
            for row in 0..2 {
                for col in 0..2 {
                    let cell = &before.rows[row].cells[col];
                    let left = utf16_to_byte(&text, cell.start).unwrap();
                    let right = utf16_to_byte(&text, cell.end).unwrap();
                    for a in pieces {
                        for b in pieces {
                            let value = format!("{a}{b}");
                            let edit = cell_patch(&text, cell.start, cell.end, &value).unwrap();
                            assert_eq!((edit.0, edit.1), (cell.start, cell.end - cell.start));
                            assert!(!edit.2.contains(['\n', '\r']));
                            let next = apply(&text, std::slice::from_ref(&edit));
                            assert_eq!(&next[..left], &text[..left]);
                            assert_eq!(&next[left + edit.2.len()..], &text[right..]);
                            let t = &tables(&next)[0];
                            assert_eq!(t.alignments, before.alignments);
                            assert_eq!(t.rows.len(), 2);
                            for (i, r) in t.rows.iter().enumerate() {
                                assert_eq!(r.header, i == 0);
                                let mut expected = contents(&text, &before.rows[i]);
                                if i == row {
                                    expected[col] = &edit.2;
                                }
                                assert_eq!(contents(&next, r), expected);
                            }
                        }
                    }
                }
            }
        }
    }
}
