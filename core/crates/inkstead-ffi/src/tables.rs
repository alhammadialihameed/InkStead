// SPDX-License-Identifier: GPL-3.0-or-later

//! Live Markdown tables. Ranges are half-open UTF-16 offsets into the original note.
use crate::TextEdit;
use inkstead_core::markdown::tables;

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum MdTableAlignment {
    Unspecified,
    Left,
    Center,
    Right,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MdTableCell {
    /// Source content, excluding outer whitespace and pipes. Escapes are intact.
    pub start: u32,
    pub end: u32,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MdTableRow {
    pub start: u32,
    pub end: u32,
    pub header: bool,
    /// Real source cells, including extras and excluding implicit padding.
    pub cells: Vec<MdTableCell>,
}

#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct MdTable {
    pub start: u32,
    pub end: u32,
    pub alignments: Vec<MdTableAlignment>,
    /// Header then data rows, without the alignment delimiter.
    pub rows: Vec<MdTableRow>,
    /// False means keep the whole table in source mode.
    pub safe_to_draw: bool,
}

#[uniffi::export]
pub fn markdown_tables(text: String) -> Vec<MdTable> {
    use tables::TableAlignment as A;
    tables::tables(&text)
        .into_iter()
        .map(|t| MdTable {
            start: t.start,
            end: t.end,
            safe_to_draw: t.safe_to_draw,
            alignments: t
                .alignments
                .into_iter()
                .map(|a| match a {
                    A::None => MdTableAlignment::Unspecified,
                    A::Left => MdTableAlignment::Left,
                    A::Center => MdTableAlignment::Center,
                    A::Right => MdTableAlignment::Right,
                })
                .collect(),
            rows: t
                .rows
                .into_iter()
                .map(|r| MdTableRow {
                    start: r.start,
                    end: r.end,
                    header: r.header,
                    cells: r
                        .cells
                        .into_iter()
                        .map(|c| MdTableCell {
                            start: c.start,
                            end: c.end,
                        })
                        .collect(),
                })
                .collect(),
        })
        .collect()
}

/// Apply once to the same snapshot. None if the range or new value is unsafe.
#[uniffi::export]
pub fn markdown_cell_patch(text: String, start: u32, end: u32, value: String) -> Option<TextEdit> {
    tables::cell_patch(&text, start, end, &value).map(|(start, len, text)| TextEdit {
        start,
        len,
        text,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{SlideSplit, slide_split_info, slide_split_patch};

    #[test]
    fn editor_records_and_patches_use_the_same_offsets() {
        let text = "😀\n\nA | B\n--|--:\nx | y";
        let t = &markdown_tables(text.into())[0];
        assert_eq!(t.start, 4);
        assert_eq!(t.alignments[1], MdTableAlignment::Right);
        let c = &t.rows[1].cells[1];
        let edit = markdown_cell_patch(text.into(), c.start, c.end, "a|b\nc".into()).unwrap();
        assert_eq!(edit.start, c.start);
        assert_eq!(edit.len, 1);
        assert_eq!(edit.text, "a\\|b&#10;c");
        let s = slide_split_info("# A\n# B".into());
        assert_eq!(s.heading_one, 2);
        let change = slide_split_patch("# A\n# B".into(), SlideSplit::HeadingOne).unwrap();
        assert_eq!(change.start, 0);
        assert_eq!(change.text, "---\nslides: h1\n---\n");
    }
}
