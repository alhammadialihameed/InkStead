// SPDX-License-Identifier: GPL-3.0-or-later

//! Rich blocks for the live editor, the reading view and slides: math
//! (MD-13), Mermaid (MD-14), highlighted code (MD-15), callouts (MD-16),
//! Pandoc columns and other fenced divs (MD-17), database views (MD-19),
//! Dataview blocks (MD-21) and handwriting blocks (MD-18).
//!
//! Ranges are UTF-16 code units. A block's range covers whole lines; its
//! content range is what the block shows (the code, the formula, the
//! callout body, the inside of a div).

use comrak::Arena;
use comrak::nodes::{AstNode, CalloutFold, NodeValue};

use super::callouts;
use super::divs;
use super::{Lines, parse};
use crate::text::Utf16Map;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum MdBlockKind {
    /// `$$ ... $$` on their own lines, or a `math` code block.
    Math,
    Mermaid,
    /// A fenced or indented code block; `info` is the language.
    Code,
    Callout,
    /// A Pandoc `.columns` div; see `columns`.
    Columns,
    /// Any other fenced div; `info` is its classes.
    Div,
    /// A `base` code block (MD-19).
    Base,
    /// A `dataview` or `dataviewjs` code block; shown with a hint, never run.
    Dataview,
    /// A line that only embeds an `.svg`: a handwriting block when an
    /// `.inkj` file sits next to it (see `Library::ink_block_refs`).
    InkBlock,
}

/// One column of a `Columns` block. `width` is a fraction of the row
/// (0.4 for 40%); the widths add up to at most 1.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct MdColumn {
    pub start: u32,
    pub end: u32,
    pub width: f32,
}

#[derive(Clone, Debug, PartialEq)]
pub struct MdBlock {
    pub start: u32,
    pub end: u32,
    pub content_start: u32,
    pub content_end: u32,
    pub kind: MdBlockKind,
    /// The language of code, the canonical callout type (or the type as
    /// written when it is unknown), the classes of a div, the embed target
    /// of an ink block.
    pub info: String,
    /// The callout title (its default title when none is written).
    pub title: String,
    /// Callouts: -1 folded, 0 not foldable, 1 foldable and open.
    pub fold: i8,
    /// Callouts: `#RRGGBB` from the metadata or the type.
    pub color: Option<String>,
    /// Nesting depth among blocks, from 1.
    pub depth: u8,
    pub columns: Vec<MdColumn>,
}

/// A block with byte ranges, before conversion.
struct Raw {
    range: std::ops::Range<usize>,
    content: std::ops::Range<usize>,
    kind: MdBlockKind,
    info: String,
    title: String,
    fold: i8,
    color: Option<String>,
    columns: Vec<(std::ops::Range<usize>, f32)>,
}

impl Raw {
    fn new(
        kind: MdBlockKind,
        range: std::ops::Range<usize>,
        content: std::ops::Range<usize>,
    ) -> Raw {
        Raw {
            range,
            content,
            kind,
            info: String::new(),
            title: String::new(),
            fold: 0,
            color: None,
            columns: Vec::new(),
        }
    }
}

fn text_of<'a>(node: &'a AstNode<'a>) -> String {
    let mut out = String::new();
    for d in node.descendants() {
        match &d.data().value {
            NodeValue::Text(t) => out.push_str(t),
            NodeValue::Code(c) => out.push_str(&c.literal),
            NodeValue::SoftBreak | NodeValue::LineBreak => out.push(' '),
            _ => {}
        }
    }
    out
}

/// The kind of a fenced code block by its language.
pub(crate) fn fence_kind(lang: &str) -> MdBlockKind {
    match lang.to_ascii_lowercase().as_str() {
        "math" | "latex-math" => MdBlockKind::Math,
        "mermaid" => MdBlockKind::Mermaid,
        "base" => MdBlockKind::Base,
        "dataview" | "dataviewjs" => MdBlockKind::Dataview,
        _ => MdBlockKind::Code,
    }
}

/// The first word of an info string.
pub(crate) fn info_lang(info: &str) -> &str {
    info.split_whitespace().next().unwrap_or("")
}

/// The target of a paragraph that is only one embed of an `.svg` file:
/// `![[x.svg]]`, `![[x.svg|300]]` or `![alt](x.svg)`.
pub(crate) fn svg_embed_target(line: &str) -> Option<String> {
    let t = line.trim();
    if let Some(inner) = t.strip_prefix("![[").and_then(|r| r.strip_suffix("]]")) {
        let target = inner.split('|').next()?.trim();
        return target
            .to_ascii_lowercase()
            .ends_with(".svg")
            .then(|| target.to_owned());
    }
    let rest = t.strip_prefix("![")?;
    let mid = rest.find("](")?;
    let url = rest[mid + 2..].strip_suffix(')')?;
    let url = url.split_whitespace().next()?.trim_matches(['<', '>']);
    url.to_ascii_lowercase()
        .ends_with(".svg")
        .then(|| crate::text::percent_decode(url))
}

/// Byte range of the content of a fenced code block: the lines between
/// the fences (to the end of the block when it is not closed).
fn fenced_content(
    lines: &Lines<'_>,
    range: &std::ops::Range<usize>,
    closed: bool,
) -> std::ops::Range<usize> {
    let first = lines.line_of(range.start);
    let start = lines.line_start(first + 1).min(range.end);
    let end = if closed {
        let last = lines.line_of(range.end.saturating_sub(1).max(range.start));
        if last > first {
            lines.line_start(last)
        } else {
            start
        }
    } else {
        range.end
    };
    start..end.max(start)
}

/// The rich blocks of a note, sorted by start (outer blocks first).
pub fn blocks(text: &str) -> Vec<MdBlock> {
    blocks_with(text, &[])
}

/// [`blocks`] with the library's custom callout types.
pub fn blocks_with(text: &str, custom: &[callouts::CalloutType]) -> Vec<MdBlock> {
    let arena = Arena::new();
    let root = parse(&arena, text);
    let lines = Lines::new(text);
    let mut raw: Vec<Raw> = Vec::new();
    for node in root.descendants() {
        let data = node.data();
        let range = lines.range(data.sourcepos);
        match &data.value {
            NodeValue::CodeBlock(cb) => {
                let lang = info_lang(&cb.info);
                let kind = if cb.fenced {
                    fence_kind(lang)
                } else {
                    MdBlockKind::Code
                };
                let content = if cb.fenced {
                    fenced_content(&lines, &range, cb.closed)
                } else {
                    range.clone()
                };
                let mut b = Raw::new(kind, range, content);
                b.info = lang.to_owned();
                raw.push(b);
            }
            NodeValue::Math(m) if m.display_math => {
                // A paragraph that holds only the formula.
                let Some(parent) = node.parent() else {
                    continue;
                };
                if !matches!(parent.data().value, NodeValue::Paragraph) {
                    continue;
                }
                let alone = parent.children().all(|c| {
                    std::ptr::eq(c, node)
                        || matches!(c.data().value, NodeValue::SoftBreak | NodeValue::LineBreak)
                        || matches!(&c.data().value, NodeValue::Text(t) if t.trim().is_empty())
                });
                if !alone {
                    continue;
                }
                let prange = lines.range(parent.data().sourcepos);
                let inner = range.start + 2..range.end.saturating_sub(2).max(range.start + 2);
                raw.push(Raw::new(MdBlockKind::Math, prange, inner));
            }
            NodeValue::Callout(c) => {
                let first_line = lines.line_text(lines.line_of(range.start));
                let after = first_line.trim_start_matches(['>', ' ']);
                let header = callouts::parse_header(after);
                let written = header
                    .as_ref()
                    .map_or(c.callout_type.clone(), |h| h.0.clone());
                let resolved = callouts::resolve(&written, c.metadata.as_deref(), custom);
                let title_node = node
                    .first_child()
                    .filter(|ch| matches!(ch.data().value, NodeValue::CalloutTitle));
                let title = match title_node {
                    Some(t) => text_of(t).trim().to_owned(),
                    None => String::new(),
                };
                let title = if title.is_empty() {
                    resolved.default_title.clone()
                } else {
                    title
                };
                let first = lines.line_of(range.start);
                let content_start = lines.line_start(first + 1).min(range.end);
                let mut b = Raw::new(
                    MdBlockKind::Callout,
                    range.clone(),
                    content_start..range.end,
                );
                b.info = resolved.name;
                b.title = title;
                b.fold = match c.fold {
                    CalloutFold::None => 0,
                    CalloutFold::Expanded => 1,
                    CalloutFold::Collapsed => -1,
                };
                b.color = Some(resolved.color);
                raw.push(b);
            }
            NodeValue::Paragraph => {
                if node.children().count() != 1 {
                    continue;
                }
                let src = &text[range.clone()];
                if let Some(target) = svg_embed_target(src) {
                    let mut b = Raw::new(MdBlockKind::InkBlock, range.clone(), range.clone());
                    b.info = target;
                    raw.push(b);
                }
            }
            _ => {}
        }
    }
    let parsed_divs = divs::parse(text);
    for div in divs::flatten(&parsed_divs) {
        if div.has_class("column") && !div.is_columns() {
            continue;
        }
        if div.is_columns() {
            let mut b = Raw::new(MdBlockKind::Columns, div.range.clone(), div.content.clone());
            b.info = div.classes.join(" ");
            let widths = div.column_widths();
            b.columns = div
                .columns()
                .iter()
                .zip(widths)
                .map(|(c, w)| (c.content.clone(), w))
                .collect();
            raw.push(b);
        } else {
            let mut b = Raw::new(MdBlockKind::Div, div.range.clone(), div.content.clone());
            b.info = div.classes.join(" ");
            raw.push(b);
        }
    }
    // Code blocks that comrak found inside a div's fences are real; the
    // paragraphs that hold the `:::` lines are not blocks.
    raw.sort_by(|a, b| {
        a.range
            .start
            .cmp(&b.range.start)
            .then(b.range.end.cmp(&a.range.end))
    });
    let map = Utf16Map::new(text);
    let depths: Vec<u8> = raw
        .iter()
        .enumerate()
        .map(|(i, b)| {
            let outer = raw
                .iter()
                .enumerate()
                .filter(|(j, o)| {
                    *j != i
                        && o.range.start <= b.range.start
                        && o.range.end >= b.range.end
                        && (o.range != b.range || *j < i)
                })
                .count();
            (outer + 1).min(u8::MAX as usize) as u8
        })
        .collect();
    raw.into_iter()
        .zip(depths)
        .map(|(b, depth)| MdBlock {
            start: map.at(b.range.start),
            end: map.at(b.range.end),
            content_start: map.at(b.content.start),
            content_end: map.at(b.content.end),
            kind: b.kind,
            info: b.info,
            title: b.title,
            fold: b.fold,
            color: b.color,
            depth,
            columns: b
                .columns
                .into_iter()
                .map(|(r, width)| MdColumn {
                    start: map.at(r.start),
                    end: map.at(r.end),
                    width,
                })
                .collect(),
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn slice(text: &str, start: u32, end: u32) -> String {
        let units: Vec<u16> = text.encode_utf16().collect();
        String::from_utf16(&units[start as usize..end as usize]).unwrap()
    }

    #[test]
    fn finds_every_kind() {
        let text = "# T\n\n$$\nE = mc^2\n$$\n\n```math\n\\int x\n```\n\n```mermaid\ngraph TD; A-->B\n```\n\n```rust\nfn main() {}\n```\n\n> [!summary]- Short\n> Body\n> > [!faq] Inner\n> > x\n\n:::: {.columns}\n::: {.column width=\"30%\"}\nLeft\n:::\n::: {.column}\nRight\n:::\n::::\n\n::: {.warning}\nCareful\n:::\n\n```base\nviews: []\n```\n\n```dataview\nLIST\n```\n\n![[_ink/a.svg]]\n\nText with $x$ inline.\n";
        let b = blocks(text);
        let kinds: Vec<MdBlockKind> = b.iter().map(|b| b.kind).collect();
        use MdBlockKind as K;
        for k in [
            K::Math,
            K::Mermaid,
            K::Code,
            K::Callout,
            K::Columns,
            K::Div,
            K::Base,
            K::Dataview,
            K::InkBlock,
        ] {
            assert!(kinds.contains(&k), "{k:?} missing in {kinds:?}");
        }
        let maths: Vec<&MdBlock> = b.iter().filter(|b| b.kind == K::Math).collect();
        assert_eq!(maths.len(), 2);
        assert_eq!(
            slice(text, maths[0].content_start, maths[0].content_end).trim(),
            "E = mc^2"
        );
        assert_eq!(
            slice(text, maths[1].content_start, maths[1].content_end),
            "\\int x\n"
        );
        let code = b.iter().find(|b| b.kind == K::Code).unwrap();
        assert_eq!(code.info, "rust");
        assert_eq!(
            slice(text, code.content_start, code.content_end),
            "fn main() {}\n"
        );
        let callouts: Vec<&MdBlock> = b.iter().filter(|b| b.kind == K::Callout).collect();
        assert_eq!(callouts.len(), 2);
        assert_eq!(
            (
                callouts[0].info.as_str(),
                callouts[0].title.as_str(),
                callouts[0].fold,
                callouts[0].depth
            ),
            ("abstract", "Short", -1, 1)
        );
        assert_eq!(
            (
                callouts[1].info.as_str(),
                callouts[1].title.as_str(),
                callouts[1].fold,
                callouts[1].depth
            ),
            ("question", "Inner", 0, 2)
        );
        let cols = b.iter().find(|b| b.kind == K::Columns).unwrap();
        assert_eq!(cols.columns.len(), 2);
        assert_eq!(
            slice(text, cols.columns[0].start, cols.columns[0].end),
            "Left\n"
        );
        assert!((cols.columns[0].width - 0.3).abs() < 1e-6);
        assert!((cols.columns[1].width - 0.7).abs() < 1e-6);
        let ink = b.iter().find(|b| b.kind == K::InkBlock).unwrap();
        assert_eq!(ink.info, "_ink/a.svg");
        assert_eq!(b.iter().find(|b| b.kind == K::Div).unwrap().info, "warning");
    }

    #[test]
    fn callout_default_titles_and_colors() {
        let b = blocks("> [!tip|red]\n> x\n");
        assert_eq!(b[0].title, "Tip");
        assert_eq!(b[0].color.as_deref(), Some("#E93147"));
        let b = blocks("> [!my-type]\n> x\n");
        assert_eq!(
            (b[0].info.as_str(), b[0].title.as_str()),
            ("my-type", "My type")
        );
        let b = blocks("- item\n  > [!note]+ In a list\n  > text\n");
        assert_eq!(b[0].fold, 1);
    }

    #[test]
    fn svg_targets() {
        assert_eq!(
            svg_embed_target("![[a b.svg|200]]").as_deref(),
            Some("a b.svg")
        );
        assert_eq!(
            svg_embed_target("![Handwriting](_ink/a%20b.svg)").as_deref(),
            Some("_ink/a b.svg")
        );
        assert_eq!(svg_embed_target("![[a.png]]"), None);
        assert_eq!(svg_embed_target("see ![[a.svg]]"), None);
    }
}
