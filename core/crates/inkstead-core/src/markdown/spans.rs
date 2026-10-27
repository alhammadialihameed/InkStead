// SPDX-License-Identifier: GPL-3.0-or-later

//! Style ranges for the Markdown editor's source and live preview modes
//! (MD-01). The apps parse nothing: they apply these ranges as text
//! attributes, and in live preview hide or fade the `Syntax` ranges on lines
//! without the cursor.

use comrak::Arena;
use comrak::nodes::{AstNode, NodeValue};

use super::{Lines, find_tags, parse};
use crate::text::Utf16Map;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum MdSpanKind {
    Heading,
    Bold,
    Italic,
    Strike,
    Highlight,
    InlineCode,
    CodeBlock,
    Quote,
    ListMarker,
    TaskOpen,
    TaskDone,
    Link,
    Wikilink,
    Embed,
    Tag,
    Url,
    FrontMatter,
    Rule,
    Table,
    Math,
    Comment,
    /// Markup characters (`#`, `**`, `[[`, `]]`, backticks, `>`, a link's
    /// `](url)`, ...) that live preview fades when the cursor is elsewhere.
    Syntax,
    /// M6: a callout (`> [!type]`), in addition to its `Quote`.
    Callout,
    /// M6: display math (`$$ ... $$` or a `math` fence).
    MathBlock,
    /// M6: a `mermaid` fence.
    Mermaid,
    /// M6: the language name of a code fence.
    CodeLang,
    /// M6: a fenced div (`:::`), level = nesting depth.
    Div,
    /// M6: the opening fence of a column after the first.
    ColumnBreak,
    /// M6: a `---` line, which splits slides.
    SlideBreak,
    /// M6: speaker notes (`Note:` to the end of the slide,
    /// `<aside class="notes">`, or an HTML comment).
    SpeakerNote,
    /// M6: a task field (`📅 2026-10-25`, `[due:: ...]`, `(@... )`).
    TaskField,
}

/// One style range, in UTF-16 code units, `end` exclusive.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct MdSpan {
    pub start: u32,
    pub end: u32,
    pub kind: MdSpanKind,
    /// Heading level (1 to 6), list or quote depth (from 1), else 0.
    pub level: u8,
}

struct Out<'t> {
    text: &'t str,
    lines: Lines<'t>,
    spans: Vec<(usize, usize, MdSpanKind, u8)>,
}

impl Out<'_> {
    fn push(&mut self, start: usize, end: usize, kind: MdSpanKind, level: u8) {
        if end > start && end <= self.text.len() {
            self.spans.push((start, end, kind, level));
        }
    }

    fn syntax(&mut self, start: usize, end: usize) {
        self.push(start, end, MdSpanKind::Syntax, 0);
    }

    /// End of the line holding `byte`, without the line break.
    fn line_end(&self, byte: usize) -> usize {
        let line = self.lines.line_of(byte);
        self.lines.line_start(line) + self.lines.line_text(line).len()
    }
}

fn depth<'a>(node: &'a AstNode<'a>, f: impl Fn(&NodeValue) -> bool) -> u8 {
    node.ancestors()
        .filter(|a| f(&a.data().value))
        .count()
        .min(u8::MAX as usize) as u8
}

fn in_code_or_link<'a>(node: &'a AstNode<'a>) -> bool {
    node.ancestors().skip(1).any(|a| {
        matches!(
            a.data().value,
            NodeValue::Link(_) | NodeValue::Image(_) | NodeValue::WikiLink(_) | NodeValue::Code(_)
        )
    })
}

fn is_quote(v: &NodeValue) -> bool {
    matches!(
        v,
        NodeValue::BlockQuote | NodeValue::MultilineBlockQuote(_) | NodeValue::Callout(_)
    )
}

/// Style ranges for `text`, sorted by start (longer ranges first).
pub fn spans(text: &str) -> Vec<MdSpan> {
    let arena = Arena::new();
    let root = parse(&arena, text);
    let mut out = Out {
        text,
        lines: Lines::new(text),
        spans: Vec::new(),
    };
    for node in root.descendants() {
        visit(&mut out, node);
    }
    super::richspans::add(text, root, &out.lines, &mut out.spans);
    let map = Utf16Map::new(text);
    let mut spans: Vec<MdSpan> = out
        .spans
        .into_iter()
        .map(|(s, e, kind, level)| MdSpan {
            start: map.at(s),
            end: map.at(e),
            kind,
            level,
        })
        .collect();
    spans.sort_by(|a, b| a.start.cmp(&b.start).then(b.end.cmp(&a.end)));
    spans.dedup();
    spans
}

fn visit<'a>(out: &mut Out<'_>, node: &'a AstNode<'a>) {
    let data = node.data();
    if matches!(data.value, NodeValue::Document) {
        return;
    }
    let r = out.lines.range(data.sourcepos);
    let (start, end) = (r.start, r.end);
    let src = &out.text[start..end];
    use MdSpanKind as K;
    match &data.value {
        NodeValue::FrontMatter(_) => out.push(start, end, K::FrontMatter, 0),
        NodeValue::Heading(h) => {
            out.push(start, end, K::Heading, h.level);
            if h.setext {
                let last = out.lines.line_of(end.saturating_sub(1));
                out.syntax(out.lines.line_start(last), end);
            } else {
                let lead = src.len() - src.trim_start_matches(' ').len();
                let hashes = src[lead..].len() - src[lead..].trim_start_matches('#').len();
                let after = &src[lead + hashes..];
                let space = after.len() - after.trim_start_matches([' ', '\t']).len();
                out.syntax(start, start + lead + hashes + space);
                if h.closed {
                    let line_end = out.line_end(start);
                    let line = &out.text[start..line_end];
                    let trimmed = line.trim_end();
                    let body = trimmed.trim_end_matches('#');
                    let body = body.trim_end_matches([' ', '\t']);
                    out.syntax(start + body.len(), start + trimmed.len());
                }
            }
        }
        NodeValue::Emph => {
            out.push(start, end, K::Italic, 0);
            out.syntax(start, start + 1);
            out.syntax(end - 1, end);
        }
        NodeValue::Strong => {
            out.push(start, end, K::Bold, 0);
            out.syntax(start, (start + 2).min(end));
            out.syntax(end.saturating_sub(2).max(start), end);
        }
        NodeValue::Strikethrough => {
            out.push(start, end, K::Strike, 0);
            let n = (src.len() - src.trim_start_matches('~').len()).clamp(1, 2);
            out.syntax(start, start + n);
            out.syntax(end.saturating_sub(n).max(start), end);
        }
        NodeValue::Highlight => {
            out.push(start, end, K::Highlight, 0);
            out.syntax(start, (start + 2).min(end));
            out.syntax(end.saturating_sub(2).max(start), end);
        }
        NodeValue::Code(c) => {
            out.push(start, end, K::InlineCode, 0);
            let n = c.num_backticks.min(src.len() / 2);
            out.syntax(start, start + n);
            out.syntax(end - n, end);
        }
        NodeValue::CodeBlock(cb) => {
            out.push(start, end, K::CodeBlock, 0);
            if cb.fenced {
                let first_end = out.line_end(start);
                out.syntax(start, first_end);
                let last = out.lines.line_of(end.saturating_sub(1));
                if cb.closed && last != out.lines.line_of(start) {
                    let ls = out.lines.line_start(last);
                    out.syntax(ls, end);
                }
            }
        }
        v if is_quote(v) => {
            let level = depth(node, is_quote);
            out.push(start, end, K::Quote, level);
            let col = data.sourcepos.start.column.max(1) - 1;
            let first = out.lines.line_of(start);
            let last = out.lines.line_of(end.saturating_sub(1).max(start));
            for line in first..=last {
                let ls = out.lines.line_start(line);
                let text = out.lines.line_text(line);
                let Some(rest) = text.get(col.min(text.len())..) else {
                    continue;
                };
                let pad = rest.len() - rest.trim_start_matches(' ').len();
                if rest[pad..].starts_with('>') {
                    let at = ls + col.min(text.len()) + pad;
                    let space = usize::from(rest[pad + 1..].starts_with(' '));
                    out.syntax(at, at + 1 + space);
                }
            }
        }
        NodeValue::Item(_) | NodeValue::TaskItem(_) => {
            let level = depth(node, |v| matches!(v, NodeValue::List(_)));
            let lead = src.len() - src.trim_start_matches(' ').len();
            let body = &src[lead..];
            let marker = if body.starts_with(['-', '*', '+']) {
                1
            } else {
                body.len() - body.trim_start_matches(|c: char| c.is_ascii_digit()).len() + 1
            };
            let marker = marker.min(body.len());
            out.push(start + lead, start + lead + marker, K::ListMarker, level);
            if let NodeValue::TaskItem(t) = &data.value {
                let sym = out.lines.offset(t.symbol_sourcepos.start);
                let box_start = sym.saturating_sub(1).max(start);
                let kind = match t.symbol {
                    Some('x' | 'X') => K::TaskDone,
                    _ => K::TaskOpen,
                };
                out.push(box_start, out.line_end(box_start), kind, level);
            }
        }
        NodeValue::Link(_) | NodeValue::Image(_) => {
            let image = matches!(data.value, NodeValue::Image(_));
            let opener = if image { "![" } else { "[" };
            if src.starts_with(opener) {
                out.push(start, end, if image { K::Embed } else { K::Link }, 0);
                let label_end = node
                    .last_child()
                    .map(|c| out.lines.range(c.data().sourcepos).end)
                    .unwrap_or(start + opener.len())
                    .clamp(start + opener.len(), end);
                out.syntax(start, start + opener.len());
                out.syntax(label_end, end);
            } else {
                out.push(start, end, K::Url, 0);
                if src.starts_with('<') && src.ends_with('>') {
                    out.syntax(start, start + 1);
                    out.syntax(end - 1, end);
                }
            }
        }
        NodeValue::WikiLink(w) => {
            out.push(start, end, if w.embed { K::Embed } else { K::Wikilink }, 0);
            let open = if src.starts_with("![[") { 3 } else { 2 };
            if src.len() >= open + 2 && src.ends_with("]]") {
                let inner = &src[open..src.len() - 2];
                match inner.find('|') {
                    // With an alias, live preview shows only the alias.
                    Some(bar) => out.syntax(start, start + open + bar + 1),
                    None => out.syntax(start, start + open),
                }
                out.syntax(end - 2, end);
            }
        }
        NodeValue::Text(_) if !in_code_or_link(node) => {
            for t in find_tags(out.text, start..end) {
                out.push(t.start, t.end, K::Tag, 0);
            }
        }
        NodeValue::ThematicBreak => out.push(start, end, K::Rule, 0),
        NodeValue::Table(_) => {
            out.push(start, end, K::Table, 0);
            let delimiter_row = out.lines.line_of(start) + 1;
            let ls = out.lines.line_start(delimiter_row);
            out.syntax(ls, ls + out.lines.line_text(delimiter_row).len());
        }
        NodeValue::Math(m) => {
            out.push(start, end, K::Math, 0);
            if m.dollar_math {
                let n = if m.display_math { 2 } else { 1 };
                if src.len() >= 2 * n {
                    out.syntax(start, start + n);
                    out.syntax(end - n, end);
                }
            }
        }
        NodeValue::CommentInline(_) | NodeValue::MultilineComment(_) => {
            out.push(start, end, K::Comment, 0)
        }
        _ => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn show(text: &str) -> Vec<(String, MdSpanKind, u8)> {
        let units: Vec<u16> = text.encode_utf16().collect();
        spans(text)
            .into_iter()
            .map(|s| {
                (
                    String::from_utf16(&units[s.start as usize..s.end as usize]).unwrap(),
                    s.kind,
                    s.level,
                )
            })
            .collect()
    }

    fn has(spans: &[(String, MdSpanKind, u8)], text: &str, kind: MdSpanKind) -> bool {
        spans.iter().any(|(t, k, _)| t == text && *k == kind)
    }

    #[test]
    fn styles_and_markers() {
        use MdSpanKind as K;
        let s = show(
            "---\na: 1\n---\n## Héading *it*\nSome **bold** ==hi== ~~x~~ `code` [[Note|alias]] ![[p.png]] #tag [l](u.md) https://x.org\n- [ ] open\n- [x] done\n  1. sub\n> quote\n\n```js\nlet a;\n```\n---\n%%hidden%% $x$\n",
        );
        assert!(
            has(&s, "---\na: 1\n---", K::FrontMatter)
                || has(&s, "---\na: 1\n---\n", K::FrontMatter)
        );
        assert!(s.contains(&("## Héading *it*".into(), K::Heading, 2)));
        assert!(has(&s, "## ", K::Syntax));
        assert!(has(&s, "*it*", K::Italic));
        assert!(has(&s, "**bold**", K::Bold));
        assert!(has(&s, "**", K::Syntax));
        assert!(has(&s, "==hi==", K::Highlight));
        assert!(has(&s, "~~x~~", K::Strike));
        assert!(has(&s, "`code`", K::InlineCode));
        assert!(has(&s, "[[Note|alias]]", K::Wikilink));
        assert!(has(&s, "[[Note|", K::Syntax));
        assert!(has(&s, "]]", K::Syntax));
        assert!(has(&s, "![[p.png]]", K::Embed));
        assert!(has(&s, "#tag", K::Tag));
        assert!(has(&s, "[l](u.md)", K::Link));
        assert!(has(&s, "](u.md)", K::Syntax));
        assert!(has(&s, "https://x.org", K::Url));
        assert!(has(&s, "[ ] open", K::TaskOpen));
        assert!(has(&s, "[x] done", K::TaskDone));
        assert!(s.contains(&("1.".into(), K::ListMarker, 2)));
        assert!(has(&s, "> ", K::Syntax));
        assert!(has(&s, "```js\nlet a;\n```", K::CodeBlock));
        assert!(has(&s, "```js", K::Syntax));
        assert!(has(&s, "---", K::Rule));
        assert!(has(&s, "%%hidden%%", K::Comment));
        assert!(has(&s, "$x$", K::Math));
    }

    #[test]
    fn utf16_offsets() {
        let text = "😀 **ب**";
        let s = spans(text);
        let bold = s.iter().find(|s| s.kind == MdSpanKind::Bold).unwrap();
        assert_eq!((bold.start, bold.end), (3, 8));
    }
}
