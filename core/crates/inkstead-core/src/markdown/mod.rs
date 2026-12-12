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
//! - [`blocks`], [`callouts`], [`divs`], [`highlight`]: rich blocks (M6).

pub mod blocks;
pub mod callouts;
pub mod divs;
pub mod embeds;
pub mod highlight;
pub mod html;
pub mod inkblocks;
pub mod links;
pub mod patch;
pub mod props;
pub(crate) mod richspans;
pub mod spans;
pub mod tables;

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

/// Parse the body once, including when YAML ends with the alternative
/// terminator `...`. A second `---` in the body is a thematic break.
pub(crate) fn parse_body<'a>(arena: &'a Arena<'a>, text: &str) -> (usize, comrak::nodes::Node<'a>) {
    if let Some((_, block)) = props::front_matter(text) {
        let mut opts = options();
        opts.extension.front_matter_delimiter = None;
        (
            block.end,
            comrak::parse_document(arena, &text[block.end..], &opts),
        )
    } else {
        (0, parse(arena, text))
    }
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

/// The tags of a note's text: front matter and inline.
pub(crate) fn note_tags(text: &str) -> Vec<String> {
    props::tags(text)
        .into_iter()
        .chain(links::extract(text).tags.into_iter().map(|t| t.tag))
        .map(|t| tag_key(&t))
        .filter(|t| !t.is_empty())
        .collect()
}

/// A tag as the index stores it: without `#`, NFC, lowercase.
pub(crate) fn tag_key(tag: &str) -> String {
    crate::text::nfc(tag.trim_start_matches('#')).to_lowercase()
}

/// One line of Markdown as plain text, for search snippets and link
/// context: block markers (quotes, callouts, headings, list items, tasks),
/// emphasis, code ticks, `%%comments%%` and link syntax are dropped; link
/// text and tags stay. `[[Note#Heading|Alias]]` gives "Alias",
/// `[[Note#Heading]]` gives "Note > Heading".
pub fn plain_line(line: &str) -> String {
    let mut s = line.trim_start();
    loop {
        let before = s;
        if let Some(r) = s.strip_prefix('>') {
            s = r.trim_start();
        }
        if s.starts_with("[!")
            && let Some(end) = s.find(']')
        {
            s = s[end + 1..].trim_start_matches(['+', '-']).trim_start();
        }
        let hashes = s.bytes().take_while(|&b| b == b'#').count();
        if (1..=6).contains(&hashes) && (s.len() == hashes || s[hashes..].starts_with([' ', '\t']))
        {
            s = s[hashes..].trim_start();
        }
        for marker in ["- ", "* ", "+ "] {
            if let Some(r) = s.strip_prefix(marker) {
                s = r.trim_start();
            }
        }
        let digits = s.bytes().take_while(u8::is_ascii_digit).count();
        if (1..=9).contains(&digits)
            && (s[digits..].starts_with(". ") || s[digits..].starts_with(") "))
        {
            s = s[digits + 2..].trim_start();
        }
        for task in ["[ ] ", "[x] ", "[X] "] {
            if let Some(r) = s.strip_prefix(task) {
                s = r.trim_start();
            }
        }
        if s == before {
            break;
        }
    }

    let chars: Vec<char> = s.chars().collect();
    let at = |i: usize| chars.get(i).copied();
    let rest = |i: usize| chars[i..].iter().collect::<String>();
    let mut out = String::new();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        let next = at(i + 1);
        if c == '\\' && next.is_some_and(|n| n.is_ascii_punctuation()) {
            out.push(chars[i + 1]);
            i += 2;
            continue;
        }
        let bang = c == '!' && next == Some('[');
        let open = if bang { i + 1 } else { i };
        if at(open) == Some('[') && at(open + 1) == Some('[') {
            let tail = rest(open + 2);
            if let Some(end) = tail.find("]]") {
                let inner = &tail[..end];
                let text = match inner.split_once('|') {
                    Some((_, alias)) => alias.trim().to_owned(),
                    None => {
                        let mut parts = inner.split('#').map(str::trim).filter(|p| !p.is_empty());
                        let mut text = parts.next().unwrap_or("").to_owned();
                        for p in parts {
                            text.push_str(" > ");
                            text.push_str(p.trim_start_matches('^'));
                        }
                        text
                    }
                };
                out.push_str(&text);
                i = open + 2 + tail[..end + 2].chars().count();
                continue;
            }
        }
        if at(open) == Some('[') {
            let tail = rest(open + 1);
            if let Some(mid) = tail.find("](")
                && let Some(close) = tail[mid + 2..].find(')')
            {
                out.push_str(&tail[..mid]);
                i = open + 1 + tail[..mid + 2 + close + 1].chars().count();
                continue;
            }
        }
        if c == '%' && next == Some('%') {
            let tail = rest(i + 2);
            i = match tail.find("%%") {
                Some(end) => i + 2 + tail[..end + 2].chars().count(),
                None => chars.len(),
            };
            continue;
        }
        if (c == '*' || c == '_' || c == '~' || c == '=') && next == Some(c) {
            i += 2;
            continue;
        }
        if c == '`' {
            i += 1;
            continue;
        }
        let prev = if i == 0 { None } else { at(i - 1) };
        if c == '*'
            && !(prev.is_none_or(char::is_whitespace) && next.is_none_or(char::is_whitespace))
        {
            i += 1;
            continue;
        }
        if c == '_'
            && !(prev.is_some_and(char::is_alphanumeric) && next.is_some_and(char::is_alphanumeric))
        {
            i += 1;
            continue;
        }
        out.push(c);
        i += 1;
    }
    out.trim_end().to_owned()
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
    fn plain_lines() {
        assert_eq!(plain_line("## A **bold** _move_"), "A bold move");
        assert_eq!(
            plain_line("- [x] See [[Lesson 10]] #bio/cell"),
            "See Lesson 10 #bio/cell"
        );
        assert_eq!(
            plain_line("> [!note]+ Read [[Cells#Membrane|the membrane]]"),
            "Read the membrane"
        );
        assert_eq!(
            plain_line("1. ![[Plan#Goals]] and [site](https://x.org) `code`"),
            "Plan > Goals and site code"
        );
        assert_eq!(
            plain_line("snake_case 2 * 3 ==hi== ~~no~~ %%hidden%% \\*star\\*"),
            "snake_case 2 * 3 hi no  *star*"
        );
        assert_eq!(
            plain_line("#tag stays, # heading goes"),
            "#tag stays, # heading goes"
        );
        assert_eq!(plain_line("# heading"), "heading");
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
