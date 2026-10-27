// SPDX-License-Identifier: GPL-3.0-or-later

//! Pandoc fenced divs (MD-17): `::: {.class key="value"}` ... `:::`, with
//! columns (`:::: {.columns}` holding `::: {.column width="40%"}`). comrak
//! has no fenced divs, so the core finds them on the raw text first. Fences
//! inside code blocks do not count. The short form `::: columns` is read
//! too. A div without a closing fence runs to the end of the note.

use std::ops::Range;

/// One fenced div. Ranges are byte offsets into the note.
#[derive(Clone, Debug, PartialEq)]
pub struct Div {
    /// From the start of the opening fence line to the end of the closing
    /// fence line (line break included when there is one).
    pub range: Range<usize>,
    /// Between the fence lines.
    pub content: Range<usize>,
    /// The opening fence line, without its line break.
    pub open: Range<usize>,
    /// The closing fence line, without its line break; `None` when the
    /// div runs to the end of the note.
    pub close: Option<Range<usize>>,
    pub id: String,
    pub classes: Vec<String>,
    pub attrs: Vec<(String, String)>,
    pub children: Vec<Div>,
    /// Nesting depth, from 1.
    pub depth: u8,
}

impl Div {
    pub fn has_class(&self, class: &str) -> bool {
        self.classes.iter().any(|c| c == class)
    }

    pub fn attr(&self, key: &str) -> Option<&str> {
        self.attrs
            .iter()
            .find(|(k, _)| k == key)
            .map(|(_, v)| v.as_str())
    }

    pub fn is_columns(&self) -> bool {
        self.has_class("columns")
    }

    /// The column divs of a `.columns` div.
    pub fn columns(&self) -> Vec<&Div> {
        self.children
            .iter()
            .filter(|c| c.has_class("column"))
            .collect()
    }

    /// Column widths as fractions of the row (summing to at most 1):
    /// widths from `width="40%"` (or `0.4`), the rest shared equally by
    /// columns without one, and scaled down when they add up to more
    /// than 100%.
    pub fn column_widths(&self) -> Vec<f32> {
        let cols = self.columns();
        let given: Vec<Option<f32>> = cols
            .iter()
            .map(|c| c.attr("width").and_then(parse_width))
            .collect();
        let sum: f32 = given.iter().flatten().sum();
        let missing = given.iter().filter(|w| w.is_none()).count();
        let scale = if sum > 1.0 { 1.0 / sum } else { 1.0 };
        let rest = if missing > 0 {
            ((1.0 - sum * scale).max(0.0)) / missing as f32
        } else {
            0.0
        };
        given
            .into_iter()
            .map(|w| w.map_or(rest, |w| w * scale))
            .collect()
    }
}

/// `40%`, `40 %`, `0.4` or `40` (percent when above 1).
pub fn parse_width(s: &str) -> Option<f32> {
    let t = s.trim();
    let (num, pct) = match t.strip_suffix('%') {
        Some(n) => (n.trim(), true),
        None => (t, false),
    };
    let v: f32 = num.parse().ok()?;
    if !v.is_finite() || v < 0.0 {
        return None;
    }
    Some(if pct || v > 1.0 { v / 100.0 } else { v })
}

/// A fence line: at least three colons, then attributes or nothing.
fn fence(line: &str) -> Option<(usize, &str)> {
    let t = line.trim_start_matches(' ');
    if line.len() - t.len() > 3 {
        return None;
    }
    let colons = t.bytes().take_while(|&b| b == b':').count();
    if colons < 3 {
        return None;
    }
    Some((colons, t[colons..].trim()))
}

/// Attributes of an opening fence: `{#id .a .b key="v"}` or a bare class
/// (`columns`), optionally followed by more colons.
type Attributes = (String, Vec<String>, Vec<(String, String)>);

fn attributes(rest: &str) -> Option<Attributes> {
    let rest = rest.trim_end_matches(':').trim();
    if rest.is_empty() {
        return None;
    }
    if let Some(inner) = rest.strip_prefix('{') {
        let inner = inner.strip_suffix('}')?;
        let mut id = String::new();
        let mut classes = Vec::new();
        let mut attrs = Vec::new();
        let chars: Vec<char> = inner.chars().collect();
        let mut i = 0;
        while i < chars.len() {
            let c = chars[i];
            if c.is_whitespace() {
                i += 1;
                continue;
            }
            let start = i;
            if c == '.' || c == '#' {
                i += 1;
                while i < chars.len() && !chars[i].is_whitespace() {
                    i += 1;
                }
                let word: String = chars[start + 1..i].iter().collect();
                if c == '.' {
                    classes.push(word);
                } else {
                    id = word;
                }
                continue;
            }
            while i < chars.len() && chars[i] != '=' && !chars[i].is_whitespace() {
                i += 1;
            }
            let key: String = chars[start..i].iter().collect();
            if i < chars.len() && chars[i] == '=' {
                i += 1;
                let value = if i < chars.len() && (chars[i] == '"' || chars[i] == '\'') {
                    let q = chars[i];
                    i += 1;
                    let vs = i;
                    while i < chars.len() && chars[i] != q {
                        i += 1;
                    }
                    let v: String = chars[vs..i].iter().collect();
                    i += 1;
                    v
                } else {
                    let vs = i;
                    while i < chars.len() && !chars[i].is_whitespace() {
                        i += 1;
                    }
                    chars[vs..i].iter().collect()
                };
                attrs.push((key, value));
            } else if !key.is_empty() {
                attrs.push((key, String::new()));
            }
        }
        return Some((id, classes, attrs));
    }
    let word = rest.split_whitespace().next()?;
    if word
        .chars()
        .all(|c| c.is_alphanumeric() || c == '-' || c == '_')
    {
        Some((String::new(), vec![word.to_owned()], Vec::new()))
    } else {
        None
    }
}

/// Lines of `text` with their byte ranges (line break excluded) and the
/// start of the next line.
pub(crate) fn lines(text: &str) -> Vec<(Range<usize>, usize)> {
    let mut out = Vec::new();
    let mut pos = 0;
    for piece in text.split_inclusive('\n') {
        let bare = piece.trim_end_matches('\n').trim_end_matches('\r');
        out.push((pos..pos + bare.len(), pos + piece.len()));
        pos += piece.len();
    }
    out
}

/// For each line, true when it is inside a fenced code block (fence
/// lines included).
pub(crate) fn code_lines(text: &str) -> Vec<bool> {
    let mut out = Vec::new();
    let mut open: Option<(char, usize)> = None;
    for (range, _) in lines(text) {
        let line = &text[range];
        let t = line.trim_start_matches(' ');
        let indent = line.len() - t.len();
        let fence_char = t.chars().next().filter(|c| *c == '`' || *c == '~');
        let run = fence_char.map_or(0, |c| t.chars().take_while(|x| *x == c).count());
        match open {
            Some((c, n)) => {
                out.push(true);
                if fence_char == Some(c) && run >= n && t[run..].trim().is_empty() && indent < 4 {
                    open = None;
                }
            }
            None => {
                if let Some(c) = fence_char
                    && run >= 3
                    && indent < 4
                    && !(c == '`' && t[run..].contains('`'))
                {
                    open = Some((c, run));
                    out.push(true);
                } else {
                    out.push(false);
                }
            }
        }
    }
    out
}

/// The fenced divs of a note, outermost first, in order.
pub fn parse(text: &str) -> Vec<Div> {
    let lines = lines(text);
    let code = code_lines(text);
    // Open divs: (opening line index, attributes).
    let mut stack: Vec<Div> = Vec::new();
    let mut top: Vec<Div> = Vec::new();
    for (i, (range, next)) in lines.iter().enumerate() {
        if code[i] {
            continue;
        }
        let line = &text[range.clone()];
        let Some((_, rest)) = fence(line) else {
            continue;
        };
        if let Some((id, classes, attrs)) = attributes(rest) {
            stack.push(Div {
                range: range.start..text.len(),
                content: *next..text.len(),
                open: range.clone(),
                close: None,
                id,
                classes,
                attrs,
                children: Vec::new(),
                depth: (stack.len() + 1).min(u8::MAX as usize) as u8,
            });
        } else if rest.is_empty() {
            let Some(mut div) = stack.pop() else {
                continue;
            };
            div.content = div.content.start..range.start;
            div.range = div.range.start..*next;
            div.close = Some(range.clone());
            match stack.last_mut() {
                Some(parent) => parent.children.push(div),
                None => top.push(div),
            }
        }
    }
    // Unclosed divs run to the end of the note.
    while let Some(div) = stack.pop() {
        match stack.last_mut() {
            Some(parent) => parent.children.push(div),
            None => top.push(div),
        }
    }
    top.sort_by_key(|d| d.range.start);
    top
}

/// Every div, depth first.
pub fn flatten(divs: &[Div]) -> Vec<&Div> {
    let mut out = Vec::new();
    for d in divs {
        out.push(d);
        out.extend(flatten(&d.children));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn columns_with_widths() {
        let text = ":::: {.columns}\n::: {.column width=\"40%\"}\nLeft\n:::\n::: {.column width=\"60%\"}\nRight\n:::\n::::\nAfter\n";
        let divs = parse(text);
        assert_eq!(divs.len(), 1);
        let d = &divs[0];
        assert!(d.is_columns());
        let cols = d.columns();
        assert_eq!(cols.len(), 2);
        assert_eq!(&text[cols[0].content.clone()], "Left\n");
        assert_eq!(&text[cols[1].content.clone()], "Right\n");
        assert_eq!(d.column_widths(), vec![0.4, 0.6]);
        assert_eq!(
            &text[d.range.clone()],
            &text[..text.len() - "After\n".len()]
        );
    }

    #[test]
    fn short_form_missing_close_and_code() {
        let text = "::: columns\n::: column\nA\n:::\n::: column\nB\n:::\n```\n:::\n```\n";
        let divs = parse(text);
        assert_eq!(divs.len(), 1);
        assert!(divs[0].close.is_none());
        assert_eq!(divs[0].column_widths(), vec![0.5, 0.5]);
        assert_eq!(divs[0].range.end, text.len());
    }

    #[test]
    fn widths_scale_down_and_share() {
        let text = "::: {.columns}\n::: {.column width=\"80%\"}\na\n:::\n::: {.column width=\"70%\"}\nb\n:::\n:::\n";
        let w = parse(text)[0].column_widths();
        assert!((w[0] - 0.8 / 1.5).abs() < 1e-6 && (w[1] - 0.7 / 1.5).abs() < 1e-6);
        let text = "::: {.columns}\n::: {.column width=\"50%\"}\na\n:::\n::: {.column}\nb\n:::\n::: {.column}\nc\n:::\n:::\n";
        assert_eq!(parse(text)[0].column_widths(), vec![0.5, 0.25, 0.25]);
    }

    #[test]
    fn other_divs_and_attributes() {
        let text = "::: {#w .warning data-x='1' key=v}\nBody\n:::\n";
        let d = &parse(text)[0];
        assert_eq!(d.id, "w");
        assert_eq!(d.classes, ["warning"]);
        assert_eq!(d.attr("data-x"), Some("1"));
        assert_eq!(d.attr("key"), Some("v"));
        assert!(parse("::::\n").is_empty());
        assert!(parse("    ::: {.x}\n").is_empty());
    }
}
