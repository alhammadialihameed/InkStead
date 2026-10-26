// SPDX-License-Identifier: GPL-3.0-or-later

//! Forgiving HTML helpers: plain text from (X)HTML that may not be valid
//! XML, entity decoding, and XML clean-up so `roxmltree` accepts XHTML
//! that uses HTML entities.

/// HTML entities that show up in books and web pages. Others stay as they
/// are.
const ENTITIES: &[(&str, char)] = &[
    ("nbsp", '\u{a0}'),
    ("amp", '&'),
    ("lt", '<'),
    ("gt", '>'),
    ("quot", '"'),
    ("apos", '\''),
    ("mdash", '\u{2014}'),
    ("ndash", '\u{2013}'),
    ("hellip", '\u{2026}'),
    ("lsquo", '\u{2018}'),
    ("rsquo", '\u{2019}'),
    ("ldquo", '\u{201c}'),
    ("rdquo", '\u{201d}'),
    ("laquo", '\u{ab}'),
    ("raquo", '\u{bb}'),
    ("copy", '\u{a9}'),
    ("reg", '\u{ae}'),
    ("trade", '\u{2122}'),
    ("shy", '\u{ad}'),
    ("middot", '\u{b7}'),
    ("bull", '\u{2022}'),
    ("eacute", '\u{e9}'),
    ("egrave", '\u{e8}'),
    ("euml", '\u{eb}'),
    ("iuml", '\u{ef}'),
    ("ouml", '\u{f6}'),
    ("uuml", '\u{fc}'),
    ("auml", '\u{e4}'),
    ("aacute", '\u{e1}'),
    ("oacute", '\u{f3}'),
    ("ccedil", '\u{e7}'),
    ("szlig", '\u{df}'),
    ("deg", '\u{b0}'),
    ("times", '\u{d7}'),
    ("zwnj", '\u{200c}'),
    ("zwj", '\u{200d}'),
    ("lrm", '\u{200e}'),
    ("rlm", '\u{200f}'),
    ("ensp", '\u{2002}'),
    ("emsp", '\u{2003}'),
    ("thinsp", '\u{2009}'),
    ("euro", '\u{20ac}'),
];

/// Decodes one entity body (without `&` and `;`).
fn entity(name: &str) -> Option<char> {
    if let Some(num) = name.strip_prefix('#') {
        let code = if let Some(hex) = num.strip_prefix('x').or_else(|| num.strip_prefix('X')) {
            u32::from_str_radix(hex, 16).ok()?
        } else {
            num.parse().ok()?
        };
        return char::from_u32(code);
    }
    ENTITIES.iter().find(|(n, _)| *n == name).map(|(_, c)| *c)
}

/// Replaces character references in text.
pub fn decode_entities(s: &str) -> String {
    if !s.contains('&') {
        return s.to_owned();
    }
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    while let Some(i) = rest.find('&') {
        out.push_str(&rest[..i]);
        let tail = &rest[i + 1..];
        match tail.find(';').filter(|&j| j <= 10) {
            Some(j) if entity(&tail[..j]).is_some() => {
                out.push(entity(&tail[..j]).unwrap_or('&'));
                rest = &tail[j + 1..];
            }
            _ => {
                out.push('&');
                rest = tail;
            }
        }
    }
    out.push_str(rest);
    out
}

/// XHTML as `roxmltree` accepts it: UTF-8 without a BOM, HTML named
/// entities turned into numeric ones, and the DOCTYPE removed.
pub fn xml_text(bytes: &[u8]) -> String {
    let text = String::from_utf8_lossy(bytes);
    let text = text.trim_start_matches('\u{feff}');
    let mut out = String::with_capacity(text.len());
    let mut rest = text;
    // Drop <!DOCTYPE ...> (with an internal subset if any).
    if let Some(i) = rest.find("<!DOCTYPE") {
        let tail = &rest[i..];
        let end = if let Some(open) = tail.find('[')
            && tail.find('>').is_some_and(|gt| open < gt)
        {
            tail.find("]>").map(|e| e + 2)
        } else {
            tail.find('>').map(|e| e + 1)
        };
        if let Some(end) = end {
            out.push_str(&rest[..i]);
            rest = &rest[i + end..];
        }
    }
    while let Some(i) = rest.find('&') {
        out.push_str(&rest[..i]);
        let tail = &rest[i + 1..];
        match tail.find(';').filter(|&j| j <= 10) {
            Some(j) => {
                let name = &tail[..j];
                let xml =
                    matches!(name, "amp" | "lt" | "gt" | "quot" | "apos") || name.starts_with('#');
                if xml {
                    out.push('&');
                    out.push_str(name);
                    out.push(';');
                } else if let Some(c) = entity(name) {
                    out.push_str(&format!("&#{};", c as u32));
                } else {
                    out.push_str("&amp;");
                    out.push_str(name);
                    out.push(';');
                }
                rest = &tail[j + 1..];
            }
            None => {
                out.push_str("&amp;");
                rest = tail;
            }
        }
    }
    out.push_str(rest);
    out
}

/// Elements whose content is never text.
const SKIP: &[&str] = &[
    "head", "script", "style", "template", "noscript", "svg", "math",
];
/// Elements that end a line of text.
const BLOCK: &[&str] = &[
    "p",
    "div",
    "br",
    "li",
    "tr",
    "h1",
    "h2",
    "h3",
    "h4",
    "h5",
    "h6",
    "blockquote",
    "section",
    "article",
    "aside",
    "header",
    "footer",
    "pre",
    "dt",
    "dd",
    "figcaption",
    "hr",
    "table",
    "ul",
    "ol",
    "nav",
    "td",
    "th",
];

/// One tag as found by [`tags`].
pub(crate) struct Tag<'a> {
    pub name: String,
    pub closing: bool,
    pub self_closing: bool,
    /// The raw text between `<` and `>`.
    pub raw: &'a str,
}

impl Tag<'_> {
    /// An attribute value, entities decoded.
    pub fn attr(&self, name: &str) -> Option<String> {
        let raw = self.raw;
        let lower = raw.to_ascii_lowercase();
        let mut from = 0;
        while let Some(pos) = lower[from..].find(name) {
            let at = from + pos;
            from = at + name.len();
            let before_ok = at == 0 || lower.as_bytes()[at - 1].is_ascii_whitespace();
            let rest = raw[at + name.len()..].trim_start();
            if !before_ok || !rest.starts_with('=') {
                continue;
            }
            let rest = rest[1..].trim_start();
            let value = if let Some(q) = rest.chars().next().filter(|c| *c == '"' || *c == '\'') {
                rest[1..].split(q).next().unwrap_or("")
            } else {
                rest.split(|c: char| c.is_whitespace() || c == '>')
                    .next()
                    .unwrap_or("")
            };
            return Some(decode_entities(value));
        }
        None
    }
}

/// One event of [`walk`].
pub(crate) enum Node<'a, 'b> {
    /// A raw text run (entities not decoded).
    Text(&'a str),
    Tag(&'b Tag<'a>),
}

/// Walks HTML: calls `f` with raw text runs and tags, in document order.
/// Comments, CDATA and processing instructions are skipped.
pub(crate) fn walk<'a>(html: &'a str, mut f: impl FnMut(Node<'a, '_>)) {
    let mut rest = html;
    while let Some(i) = rest.find('<') {
        f(Node::Text(&rest[..i]));
        let tail = &rest[i..];
        if let Some(body) = tail.strip_prefix("<!--") {
            rest = body.find("-->").map_or("", |e| &body[e + 3..]);
            continue;
        }
        if let Some(body) = tail.strip_prefix("<![CDATA[") {
            match body.find("]]>") {
                Some(e) => {
                    f(Node::Text(&body[..e]));
                    rest = &body[e + 3..];
                }
                None => rest = "",
            }
            continue;
        }
        if tail.starts_with("<!") || tail.starts_with("<?") {
            rest = tail.find('>').map_or("", |e| &tail[e + 1..]);
            continue;
        }
        let Some(end) = tag_end(tail) else {
            f(Node::Text(tail));
            return;
        };
        let raw = &tail[1..end];
        let closing = raw.starts_with('/');
        let body = raw.trim_start_matches('/');
        let name: String = body
            .chars()
            .take_while(|c| c.is_alphanumeric() || *c == ':' || *c == '-')
            .collect::<String>()
            .to_ascii_lowercase();
        let name = name.rsplit(':').next().unwrap_or("").to_owned();
        if name.is_empty() {
            f(Node::Text("<"));
            rest = &tail[1..];
            continue;
        }
        let self_closing = raw.ends_with('/');
        f(Node::Tag(&Tag {
            name,
            closing,
            self_closing,
            raw: body,
        }));
        rest = &tail[end + 1..];
    }
    f(Node::Text(rest));
}

/// The index of the `>` that ends the tag starting at `s[0] == '<'`,
/// skipping `>` inside quoted attribute values.
fn tag_end(s: &str) -> Option<usize> {
    let mut quote: Option<char> = None;
    for (i, c) in s.char_indices().skip(1) {
        match quote {
            Some(q) if c == q => quote = None,
            Some(_) => {}
            None if c == '"' || c == '\'' => quote = Some(c),
            None if c == '>' => return Some(i),
            None => {}
        }
    }
    None
}

/// The readable text of an (X)HTML document: block elements end lines,
/// whitespace collapses, `head`, `script` and `style` are skipped.
pub fn to_text(html: &str) -> String {
    let mut out = String::new();
    let mut skip_depth: Vec<String> = Vec::new();
    let mut pre = 0usize;
    let mut pending_space = false;
    walk(html, |node| match node {
        Node::Text(text) => {
            if !skip_depth.is_empty() || text.is_empty() {
                return;
            }
            let text = decode_entities(text);
            if pre > 0 {
                out.push_str(&text);
                return;
            }
            for c in text.chars() {
                if c.is_whitespace() && c != '\u{a0}' {
                    pending_space = true;
                } else {
                    if pending_space && !out.is_empty() && !out.ends_with('\n') {
                        out.push(' ');
                    }
                    pending_space = false;
                    out.push(c);
                }
            }
        }
        Node::Tag(tag) => {
            if SKIP.contains(&tag.name.as_str()) && !tag.self_closing {
                if tag.closing {
                    if skip_depth.last() == Some(&tag.name) {
                        skip_depth.pop();
                    }
                } else {
                    skip_depth.push(tag.name.clone());
                }
                return;
            }
            if !skip_depth.is_empty() {
                return;
            }
            if tag.name == "pre" {
                if tag.closing {
                    pre = pre.saturating_sub(1);
                } else {
                    pre += 1;
                }
            }
            if BLOCK.contains(&tag.name.as_str()) {
                if tag.name == "td" || tag.name == "th" {
                    if tag.closing && !out.ends_with('\n') {
                        out.push('\t');
                    }
                } else if !out.is_empty() && !out.ends_with('\n') {
                    out.push('\n');
                }
                pending_space = false;
            }
        }
    });
    let lines: Vec<&str> = out.lines().map(str::trim_end).collect();
    let mut text = lines.join("\n");
    while text.contains("\n\n\n") {
        text = text.replace("\n\n\n", "\n\n");
    }
    text.trim().to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn text_from_broken_xhtml() {
        let html = "<html><head><title>T</title><style>p{}</style></head><body>\
            <h1>Chapter&nbsp;1</h1><p>The <b>cell</b> is   small.<p>Second &amp; last <br>line\
            <script>var x = '<p>';</script></body>";
        assert_eq!(
            to_text(html),
            "Chapter\u{a0}1\nThe cell is small.\nSecond & last\nline"
        );
    }

    #[test]
    fn xml_text_turns_html_entities_numeric() {
        let x = xml_text(b"\xef\xbb\xbf<!DOCTYPE html><p>a&nbsp;b &amp; c &bogus; d & e</p>");
        assert_eq!(x, "<p>a&#160;b &amp; c &amp;bogus; d &amp; e</p>");
        assert!(roxmltree::Document::parse(&x).is_ok());
    }

    #[test]
    fn attributes_are_read() {
        let mut hrefs = Vec::new();
        walk(
            "<a class=x href=\"ch1.xhtml#a&amp;b\">x</a><img src='i.png'/>",
            |node| match node {
                Node::Text(_) => {}
                Node::Tag(t) => {
                    if let Some(h) = t.attr("href").or_else(|| t.attr("src")) {
                        hrefs.push(h);
                    }
                }
            },
        );
        assert_eq!(hrefs, ["ch1.xhtml#a&b", "i.png"]);
    }
}
