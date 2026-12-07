// SPDX-License-Identifier: GPL-3.0-or-later

//! Links and tags in a note, with their positions, for the index
//! (backlinks, tags) and for updating links when items are renamed or
//! moved (MD-07). Links and tags in code are not links or tags.

use std::ops::Range;

use comrak::Arena;
use comrak::nodes::{AstNode, NodeValue};

use super::{Lines, find_tags, parse};
use crate::text::percent_decode;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LinkKind {
    /// `[[target#anchor|alias]]` or `![[...]]`.
    Wiki,
    /// `[text](target)` or `![alt](target)`.
    Markdown,
}

/// One link to a note or file in the library.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Link {
    pub kind: LinkKind,
    pub embed: bool,
    /// The target without anchor, percent-decoded for Markdown links.
    pub target: String,
    /// What follows `#`, if anything.
    pub anchor: Option<String>,
    /// Line of the link, from 0.
    pub line: u32,
    /// Byte range of the target as written (without anchor and alias), when
    /// it is in the text itself (not in a reference definition).
    pub target_range: Option<Range<usize>>,
    /// The Markdown target was written in `<...>`.
    pub angle: bool,
}

/// One tag in the text.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TagRef {
    /// As written, without `#`.
    pub tag: String,
    pub line: u32,
}

/// Links and tags of a note.
#[derive(Clone, Debug, Default)]
pub struct Extracted {
    pub links: Vec<Link>,
    pub tags: Vec<TagRef>,
}

/// True when `url` names a scheme (`https:`, `mailto:`, ...), so it does
/// not point into the library. A Windows drive letter is not a scheme here
/// either way.
pub(crate) fn has_scheme(url: &str) -> bool {
    match url.find(':') {
        Some(i) if i > 1 => url[..i]
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '+' | '-' | '.')),
        _ => false,
    }
}

fn in_code_or_link<'a>(node: &'a AstNode<'a>) -> bool {
    node.ancestors().skip(1).any(|a| {
        matches!(
            a.data().value,
            NodeValue::Link(_) | NodeValue::Image(_) | NodeValue::WikiLink(_) | NodeValue::Code(_)
        )
    })
}

fn tag_ranges_at<'a>(node: &'a AstNode<'a>, text: &str, lines: &Lines<'_>) -> Vec<Range<usize>> {
    let data = node.data();
    if matches!(data.value, NodeValue::Text(_)) && !in_code_or_link(node) {
        find_tags(text, lines.range(data.sourcepos))
    } else {
        Vec::new()
    }
}

/// Source ranges of inline tags in a Markdown body.
pub(crate) fn tag_ranges(body: &str) -> Vec<Range<usize>> {
    let arena = Arena::new();
    let mut options = super::options();
    options.extension.front_matter_delimiter = None;
    let root = comrak::parse_document(&arena, body, &options);
    let lines = Lines::new(body);
    let mut ranges: Vec<_> = root
        .descendants()
        .flat_map(|node| tag_ranges_at(node, body, &lines))
        .collect();
    ranges.sort_unstable_by_key(|range| (range.start, range.end));
    ranges.dedup();
    ranges
}

/// Splits the inside of a wikilink (`target#anchor|alias`) and returns the
/// byte range of `target` within `inner`, and the anchor.
fn split_wiki(inner: &str) -> (Range<usize>, Option<String>) {
    let target_end = inner.find('|').unwrap_or(inner.len());
    let mut target = &inner[..target_end];
    // A pipe escaped for a table cell (`[[a\|b]]`).
    if let Some(t) = target.strip_suffix('\\') {
        target = t;
    }
    match target.find('#') {
        Some(i) => (0..i, Some(target[i + 1..].to_owned())),
        None => (0..target.len(), None),
    }
}

/// Finds the destination of an inline Markdown link `[label](dest "title")`
/// in `src` (the node's source), starting the search at `label_end`, the
/// offset just after the label's content.
fn md_destination(src: &str, label_end: usize) -> Option<(Range<usize>, bool)> {
    let rest = src.get(label_end..)?;
    let open = rest.strip_prefix("](")?;
    let mut start = label_end + 2;
    let skipped = open.len() - open.trim_start().len();
    start += skipped;
    let open = open.trim_start();
    if let Some(inner) = open.strip_prefix('<') {
        let end = inner.find('>')?;
        return Some((start + 1..start + 1 + end, true));
    }
    let mut depth = 0i32;
    let mut escaped = false;
    for (i, c) in open.char_indices() {
        if escaped {
            escaped = false;
            continue;
        }
        match c {
            '\\' => escaped = true,
            '(' => depth += 1,
            ')' if depth == 0 => return Some((start..start + i, false)),
            ')' => depth -= 1,
            c if c.is_whitespace() => return Some((start..start + i, false)),
            _ => {}
        }
    }
    None
}

/// Links and tags in `text`. Tags in front matter come from
/// [`super::props`], not from here.
pub fn extract(text: &str) -> Extracted {
    let arena = Arena::new();
    let root = parse(&arena, text);
    let lines = Lines::new(text);
    let mut out = Extracted::default();
    for node in root.descendants() {
        let data = node.data();
        let range = lines.range(data.sourcepos);
        let line = data.sourcepos.start.line.max(1) as u32 - 1;
        match &data.value {
            NodeValue::WikiLink(w) => {
                let src = &text[range.clone()];
                let skip = if src.starts_with("![[") { 3 } else { 2 };
                let inner_ok = src.len() >= skip + 2 && src.ends_with("]]");
                let (target_range, anchor) = if inner_ok {
                    let inner = &src[skip..src.len() - 2];
                    let (r, anchor) = split_wiki(inner);
                    let base = range.start + skip;
                    (Some(base + r.start..base + r.end), anchor)
                } else {
                    (None, split_wiki(&w.url).1)
                };
                let target = match &target_range {
                    Some(r) => text[r.clone()].trim().to_owned(),
                    None => w.url.split('#').next().unwrap_or("").trim().to_owned(),
                };
                out.links.push(Link {
                    kind: LinkKind::Wiki,
                    embed: w.embed,
                    target,
                    anchor,
                    line,
                    target_range,
                    angle: false,
                });
            }
            NodeValue::Link(l) | NodeValue::Image(l) => {
                let embed = matches!(data.value, NodeValue::Image(_));
                let url = l.url.as_str();
                if url.is_empty() || url.starts_with('#') || has_scheme(url) {
                    continue;
                }
                let src = &text[range.clone()];
                let opener = if embed { "![" } else { "[" };
                if !src.starts_with(opener) {
                    // An autolink: never a library path.
                    continue;
                }
                let label_end = node
                    .last_child()
                    .map(|c| lines.range(c.data().sourcepos).end - range.start)
                    .unwrap_or(opener.len());
                let found = md_destination(src, label_end);
                let (target_range, angle) = match found {
                    Some((r, angle)) => (Some(range.start + r.start..range.start + r.end), angle),
                    None => (None, false),
                };
                let (path, anchor) = match url.find('#') {
                    Some(i) => (&url[..i], Some(percent_decode(&url[i + 1..]))),
                    None => (url, None),
                };
                // The written target without its anchor.
                let target_range = target_range.map(|r| {
                    let written = &text[r.clone()];
                    match written.find('#') {
                        Some(i) => r.start..r.start + i,
                        None => r,
                    }
                });
                out.links.push(Link {
                    kind: LinkKind::Markdown,
                    embed,
                    target: percent_decode(path),
                    anchor,
                    line,
                    target_range,
                    angle,
                });
            }
            NodeValue::Text(_) => {
                for r in tag_ranges_at(node, text, &lines) {
                    out.tags.push(TagRef {
                        tag: text[r.start + 1..r.end].to_owned(),
                        line: lines.line_of(r.start) as u32,
                    });
                }
            }
            _ => {}
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_links_and_tags() {
        let text = "---\ntags: [x]\n---\n# Title #intro\n\
                    See [[Cells#Membrane|the membrane]] and ![[photo.png|300]].\n\
                    A [link](../Other%20note.md#Part) and [x](<My file.md>) and [web](https://x.org).\n\
                    `[[not a link]]` #tag/sub\n\n```\n[[code]] #nope\n```\n[ref]: Ref.md\n[r][ref]\n";
        let ex = extract(text);
        let targets: Vec<(&str, bool, Option<&str>)> = ex
            .links
            .iter()
            .map(|l| (l.target.as_str(), l.embed, l.anchor.as_deref()))
            .collect();
        assert_eq!(
            targets,
            [
                ("Cells", false, Some("Membrane")),
                ("photo.png", true, None),
                ("../Other note.md", false, Some("Part")),
                ("My file.md", false, None),
                ("Ref.md", false, None),
            ]
        );
        let wiki = &ex.links[0];
        assert_eq!(&text[wiki.target_range.clone().unwrap()], "Cells");
        assert_eq!(wiki.line, 4);
        let md = &ex.links[2];
        assert_eq!(
            &text[md.target_range.clone().unwrap()],
            "../Other%20note.md"
        );
        assert!(ex.links[3].angle);
        assert_eq!(
            &text[ex.links[3].target_range.clone().unwrap()],
            "My file.md"
        );
        assert_eq!(ex.links[4].target_range, None);
        let tags: Vec<&str> = ex.tags.iter().map(|t| t.tag.as_str()).collect();
        assert_eq!(tags, ["intro", "tag/sub"]);
        assert!(has_scheme("mailto:x"));
        assert!(!has_scheme("C:/x"));
        assert!(!has_scheme("a/b:c"));
    }
}
