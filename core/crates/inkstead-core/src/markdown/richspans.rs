// SPDX-License-Identifier: GPL-3.0-or-later

//! The M6 style ranges (MD-13 to MD-20): callouts, display math, Mermaid,
//! code fence languages, fenced divs and column breaks, slide breaks,
//! speaker notes and task fields. Added to [`super::spans::spans`].

use comrak::nodes::{AstNode, NodeValue};

use super::Lines;
use super::blocks::{fence_kind, info_lang};
use super::divs;
use super::spans::MdSpanKind as K;
use crate::markdown::blocks::MdBlockKind;

type Out = Vec<(usize, usize, K, u8)>;

fn push(out: &mut Out, text: &str, start: usize, end: usize, kind: K, level: u8) {
    if end > start && end <= text.len() {
        out.push((start, end, kind, level));
    }
}

pub(crate) fn add<'a>(text: &str, root: &'a AstNode<'a>, lines: &Lines<'_>, out: &mut Out) {
    let mut breaks: Vec<usize> = Vec::new();
    for node in root.descendants() {
        let data = node.data();
        let r = lines.range(data.sourcepos);
        let (start, end) = (r.start, r.end);
        match &data.value {
            NodeValue::Callout(_) => {
                let depth = node
                    .ancestors()
                    .filter(|a| matches!(a.data().value, NodeValue::Callout(_)))
                    .count()
                    .min(255) as u8;
                push(out, text, start, end, K::Callout, depth);
                // `[!type]-` on the first line is markup.
                let first = lines.line_text(lines.line_of(start));
                let ls = lines.line_start(lines.line_of(start));
                if let Some(open) = first.find("[!")
                    && let Some(close) = first[open..].find(']')
                {
                    let mut e = open + close + 1;
                    if first[e..].starts_with(['+', '-']) {
                        e += 1;
                    }
                    push(out, text, ls + open, ls + e, K::Syntax, 0);
                }
            }
            NodeValue::Math(m) if m.display_math => {
                push(out, text, start, end, K::MathBlock, 0);
            }
            NodeValue::CodeBlock(cb) if cb.fenced => {
                let lang = info_lang(&cb.info);
                match fence_kind(lang) {
                    MdBlockKind::Math => push(out, text, start, end, K::MathBlock, 0),
                    MdBlockKind::Mermaid => push(out, text, start, end, K::Mermaid, 0),
                    _ => {}
                }
                if !lang.is_empty() {
                    let first = lines.line_text(lines.line_of(start));
                    if let Some(at) = first.find(lang) {
                        let ls = lines.line_start(lines.line_of(start));
                        push(out, text, ls + at, ls + at + lang.len(), K::CodeLang, 0);
                    }
                }
            }
            NodeValue::ThematicBreak => {
                let line = lines.line_text(lines.line_of(start));
                if line.trim() == "---" {
                    push(out, text, start, end, K::SlideBreak, 0);
                    breaks.push(start);
                }
            }
            NodeValue::HtmlBlock(h) => {
                let lit = h.literal.trim_start();
                if lit.starts_with("<!--")
                    || lit.to_lowercase().starts_with("<aside class=\"notes\"")
                {
                    push(out, text, start, end, K::SpeakerNote, 0);
                }
            }
            NodeValue::Paragraph => {
                // `Note:` / `Notes:` runs to the next slide break.
                let first = lines.line_text(lines.line_of(start));
                let lower = first.trim_start().to_lowercase();
                if lower.starts_with("note:") || lower.starts_with("notes:") {
                    let next = breaks_after(text, start);
                    push(out, text, start, next, K::SpeakerNote, 0);
                }
            }
            NodeValue::TaskItem(_) => {
                let line_no = lines.line_of(start);
                let ls = lines.line_start(line_no);
                let line = lines.line_text(line_no);
                for r in crate::tasks::fields::field_ranges(line) {
                    push(out, text, ls + r.start, ls + r.end, K::TaskField, 0);
                }
            }
            _ => {}
        }
    }
    // Fenced divs: the whole div, its fences as markup, and a break before
    // every column after the first.
    for div in divs::flatten(&divs::parse(text)) {
        push(out, text, div.range.start, div.range.end, K::Div, div.depth);
        push(out, text, div.open.start, div.open.end, K::Syntax, 0);
        if let Some(c) = &div.close {
            push(out, text, c.start, c.end, K::Syntax, 0);
        }
        if div.is_columns() {
            for col in div.columns().iter().skip(1) {
                push(out, text, col.open.start, col.open.end, K::ColumnBreak, 0);
            }
        }
    }
}

/// Where the slide that holds `at` ends: the next `---` line, or the end.
fn breaks_after(text: &str, at: usize) -> usize {
    let mut pos = at;
    let mut in_code = false;
    for line in text[at..].split_inclusive('\n') {
        let t = line.trim();
        if t.starts_with("```") || t.starts_with("~~~") {
            in_code = !in_code;
        }
        if !in_code && t == "---" && pos > at {
            // Up to the end of the line before.
            return text[..pos].trim_end_matches(['\n', '\r']).len();
        }
        pos += line.len();
    }
    text.trim_end_matches(['\n', '\r']).len().max(at)
}

#[cfg(test)]
mod tests {
    use super::super::spans::{MdSpanKind, spans};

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

    fn has(s: &[(String, MdSpanKind, u8)], text: &str, kind: MdSpanKind) -> bool {
        s.iter().any(|(t, k, _)| t == text && *k == kind)
    }

    #[test]
    fn rich_spans() {
        use MdSpanKind as K;
        let text = "> [!tip]- Title\n> body\n\n$$\nx^2\n$$\n\n```mermaid\ngraph TD\n```\n\n```rust\nfn a() {}\n```\n\n:::: columns\n::: column\nA\n:::\n::: column\nB\n:::\n::::\n\n---\n\nNote: say hi\n\n- [ ] Task 📅 2026-10-25 [priority:: high]\n\n<!-- presenter -->\n";
        let s = show(text);
        assert!(
            has(&s, "> [!tip]- Title\n> body", K::Callout)
                || s.iter()
                    .any(|(t, k, _)| *k == K::Callout && t.starts_with("> [!tip]")),
            "{s:?}"
        );
        assert!(has(&s, "[!tip]-", K::Syntax));
        assert!(
            s.iter()
                .any(|(t, k, _)| *k == K::MathBlock && t.contains("x^2"))
        );
        assert!(
            s.iter()
                .any(|(t, k, _)| *k == K::Mermaid && t.contains("graph TD"))
        );
        assert!(has(&s, "rust", K::CodeLang));
        assert!(has(&s, "mermaid", K::CodeLang));
        assert!(
            s.iter()
                .any(|(t, k, l)| *k == K::Div && *l == 1 && t.starts_with(":::: columns"))
        );
        assert!(has(&s, "::: column", K::ColumnBreak));
        assert_eq!(s.iter().filter(|(_, k, _)| *k == K::ColumnBreak).count(), 1);
        assert!(has(&s, "---", K::SlideBreak));
        assert!(
            s.iter()
                .any(|(t, k, _)| *k == K::SpeakerNote && t.starts_with("Note: say hi"))
        );
        assert!(has(&s, "📅 2026-10-25", K::TaskField));
        assert!(has(&s, "[priority:: high]", K::TaskField));
        assert!(
            s.iter()
                .any(|(t, k, _)| *k == K::SpeakerNote && t.starts_with("<!--"))
        );
    }
}
