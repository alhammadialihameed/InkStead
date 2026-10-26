// SPDX-License-Identifier: GPL-3.0-or-later

//! Markdown: the one parser for all apps (MD-02). CommonMark and GFM come
//! from comrak; the Obsidian additions (wikilinks, embeds, `==highlight==`,
//! `%%comments%%`, callouts) are comrak extensions, tags are found by the
//! core in text nodes.
//!
//! - [`spans`]: style ranges for the source and live preview editors.
//! - [`html`]: the reading view.
//! - [`props`]: YAML front matter.
//! - [`links`]: links and tags, for the index and for link updates.

pub mod html;
pub mod links;
pub mod props;
pub mod spans;

use comrak::nodes::{LineColumn, Sourcepos};
use comrak::{Arena, Options};

/// The comrak options the core parses with.
pub(crate) fn options() -> Options<'static> {
    let mut o = Options::default();
    let e = &mut o.extension;
    e.strikethrough = true;
    e.table = true;
    e.autolink = true;
    e.tasklist = true;
    e.footnotes = true;
    e.front_matter_delimiter = Some("---".to_owned());
    e.math_dollars = true;
    e.wikilinks_title_after_pipe = true;
    e.highlight = true;
    e.ofm_comments = true;
    e.ofm_callouts = true;
    o.parse.relaxed_tasklist_matching = true;
    // A single line break is a line break (MD-02.4).
    o.render.hardbreaks = true;
    // Raw HTML is shown as text; nothing from a note can run (MD-02).
    o.render.escape = true;
    o.render.tasklist_classes = true;
    o
}

/// Parses `text` into `arena` with [`options`].
pub(crate) fn parse<'a>(arena: &'a Arena<'a>, text: &str) -> comrak::nodes::Node<'a> {
    comrak::parse_document(arena, text, &options())
}

/// Byte offsets of line starts, to turn comrak's line and column positions
/// into byte offsets.
pub(crate) struct Lines<'t> {
    text: &'t str,
    starts: Vec<usize>,
}

impl<'t> Lines<'t> {
    pub fn new(text: &'t str) -> Self {
        let mut starts = vec![0];
        starts.extend(memchr_newlines(text).map(|i| i + 1));
        Lines { text, starts }
    }

    /// Byte offset of a position (comrak lines and columns count from 1;
    /// columns are bytes).
    pub fn offset(&self, lc: LineColumn) -> usize {
        let line = lc.line.max(1) - 1;
        let start = self.starts.get(line).copied().unwrap_or(self.text.len());
        (start + lc.column.max(1) - 1).min(self.text.len())
    }

    /// Byte range of a node: from its first byte to just after its last.
    pub fn range(&self, sp: Sourcepos) -> std::ops::Range<usize> {
        let start = self.offset(sp.start);
        let end = if sp.end.column == 0 {
            // An empty end position means "before the end line".
            self.starts
                .get(sp.end.line.max(1) - 1)
                .copied()
                .unwrap_or(self.text.len())
        } else {
            self.offset(sp.end) + 1
        };
        let end = end.min(self.text.len()).max(start);
        // Never split a character.
        let mut end = end;
        while !self.text.is_char_boundary(end) {
            end += 1;
        }
        let mut start = start;
        while !self.text.is_char_boundary(start) {
            start -= 1;
        }
        start..end
    }

    /// The line (from 0) that holds byte offset `byte`.
    pub fn line_of(&self, byte: usize) -> usize {
        match self.starts.binary_search(&byte) {
            Ok(i) => i,
            Err(i) => i - 1,
        }
    }

    /// The text of line `line` (from 0), without the line break.
    pub fn line_text(&self, line: usize) -> &'t str {
        let start = self.starts.get(line).copied().unwrap_or(self.text.len());
        let end = self
            .starts
            .get(line + 1)
            .map_or(self.text.len(), |&s| s - 1);
        self.text[start..end.max(start)].trim_end_matches('\r')
    }

    pub fn line_start(&self, line: usize) -> usize {
        self.starts.get(line).copied().unwrap_or(self.text.len())
    }
}

fn memchr_newlines(text: &str) -> impl Iterator<Item = usize> + '_ {
    text.bytes()
        .enumerate()
        .filter(|&(_, b)| b == b'\n')
        .map(|(i, _)| i)
}

fn is_tag_char(c: char) -> bool {
    c.is_alphanumeric()
        || matches!(c, '_' | '-' | '/')
        || unicode_normalization::char::is_combining_mark(c)
}

/// Finds `#tags` in `text[range]`: `#` at the start of a line or after
/// white space, followed by letters, digits, `_`, `-` and `/`, with at
/// least one character that is not a digit (MD-09). Returns the byte ranges
/// of the tags, `#` included.
pub(crate) fn find_tags(text: &str, range: std::ops::Range<usize>) -> Vec<std::ops::Range<usize>> {
    let mut out = Vec::new();
    let slice = &text[range.clone()];
    for (i, _) in slice.match_indices('#') {
        let at = range.start + i;
        let before = text[..at].chars().next_back();
        if before.is_some_and(|c| !c.is_whitespace()) {
            continue;
        }
        let rest = &text[at + 1..range.end];
        let mut len = 0;
        for c in rest.chars() {
            if !is_tag_char(c) {
                break;
            }
            len += c.len_utf8();
        }
        let mut tag = &rest[..len];
        while let Some(t) = tag.strip_suffix('/') {
            tag = t;
        }
        if tag.is_empty() || tag.starts_with('/') || tag.chars().all(|c| c.is_ascii_digit()) {
            continue;
        }
        out.push(at..at + 1 + tag.len());
    }
    out
}

/// A tag as the index stores it: without `#`, NFC, lowercase.
pub(crate) fn tag_key(tag: &str) -> String {
    crate::text::nfc(tag.trim_start_matches('#')).to_lowercase()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tags(s: &str) -> Vec<&str> {
        find_tags(s, 0..s.len())
            .into_iter()
            .map(|r| &s[r])
            .collect()
    }

    #[test]
    fn tag_rules() {
        assert_eq!(
            tags("#a #b/c x#no #123 #1a #ملاحظات #x/ (#y)"),
            ["#a", "#b/c", "#1a", "#ملاحظات", "#x"]
        );
        assert_eq!(tags("# Heading"), Vec::<&str>::new());
    }

    #[test]
    fn line_positions() {
        let lines = Lines::new("ab\ncdé\n\nx");
        assert_eq!(lines.line_text(3), "x");
        assert_eq!(lines.line_text(1), "cdé");
        assert_eq!(lines.line_text(2), "");
        assert_eq!(lines.line_of(4), 1);
        assert_eq!(lines.offset(LineColumn { line: 2, column: 3 }), 5);
    }
}
