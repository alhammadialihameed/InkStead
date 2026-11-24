// SPDX-License-Identifier: GPL-3.0-or-later

//! HTML to Markdown for notes from other apps (ORG-19): Evernote's ENML and
//! the HTML of a OneNote web page export.
//!
//! The reader is forgiving on purpose: neither source is strict XML (ENML
//! uses HTML entities, OneNote writes unquoted attributes and Office
//! conditional comments), so tags are matched loosely and unknown tags are
//! dropped with their text kept. Headings, paragraphs, lists, task lists,
//! quotes, code, tables, links, pictures, bold, italic, strikethrough and
//! highlight are carried over; colors, fonts and layout are not.

use std::collections::HashMap;

/// A start tag: lowercase name and attributes (names lowercase, values
/// with entities resolved).
#[derive(Clone, Debug, Default)]
pub(crate) struct Tag {
    pub name: String,
    pub attrs: HashMap<String, String>,
}

impl Tag {
    pub fn attr(&self, name: &str) -> Option<&str> {
        self.attrs.get(name).map(String::as_str)
    }

    /// The value of one property in the `style` attribute, lowercase.
    fn style(&self, property: &str) -> Option<String> {
        let style = self.attr("style")?;
        style.split(';').find_map(|decl| {
            let (k, v) = decl.split_once(':')?;
            (k.trim().eq_ignore_ascii_case(property)).then(|| v.trim().to_lowercase())
        })
    }
}

/// What the source app supplies while a note is converted.
pub(crate) trait Resolve {
    /// Markdown for a picture or an attached file (`<img>`, `<en-media>`),
    /// or `None` when it is not there.
    fn embed(&mut self, tag: &Tag) -> Option<String>;
    /// The destination to write for a link, or `None` to keep only the
    /// link text.
    fn link(&mut self, href: &str, text: &str) -> Option<String>;
}

/// What a conversion left out, for the report.
#[derive(Debug, Default, PartialEq, Eq)]
pub(crate) struct Skipped {
    /// Encrypted passages (`<en-crypt>`).
    pub encrypted: u32,
    /// Pictures or files that were referred to but not found.
    pub missing: u32,
    /// Embedded objects, frames and scripts, by tag name.
    pub unsupported: Vec<String>,
}

pub(crate) struct Converted {
    pub markdown: String,
    /// The text of `<title>`, if any.
    pub title: Option<String>,
    pub skipped: Skipped,
}

/// For a OneNote To Do tag (`data-tag="to-do"`, ticked
/// `"to-do:completed"`, possibly among other tags): whether it is ticked.
fn todo_tag(tag: &Tag) -> Option<bool> {
    let tags = tag.attr("data-tag")?;
    tags.split(',')
        .map(str::trim)
        .find(|t| t.starts_with("to-do"))
        .map(|t| t.ends_with(":completed"))
}

/// Converts an HTML or ENML fragment or document to Markdown.
pub(crate) fn to_markdown(html: &str, resolve: &mut dyn Resolve) -> Converted {
    let mut c = Converter::new(resolve);
    for token in Tokens::new(html) {
        c.token(token);
    }
    c.finish()
}

// ---------------------------------------------------------------- tokens

#[derive(Debug)]
enum Token {
    Start(Tag, bool),
    End(String),
    Text(String),
}

struct Tokens<'a> {
    src: &'a str,
    pos: usize,
    /// Inside `<script>`, `<style>`, `<title>` or `<textarea>`: everything
    /// up to the end tag is text.
    raw_until: Option<String>,
}

impl<'a> Tokens<'a> {
    fn new(src: &'a str) -> Self {
        Tokens {
            src,
            pos: 0,
            raw_until: None,
        }
    }
}

impl Iterator for Tokens<'_> {
    type Item = Token;

    fn next(&mut self) -> Option<Token> {
        loop {
            let rest = &self.src[self.pos..];
            if rest.is_empty() {
                return None;
            }
            if let Some(name) = self.raw_until.take() {
                let close = format!("</{name}");
                let end = find_ci(rest, &close).unwrap_or(rest.len());
                self.pos += end;
                return Some(Token::Text(rest[..end].to_owned()));
            }
            if !rest.starts_with('<') {
                let end = rest.find('<').unwrap_or(rest.len());
                self.pos += end;
                return Some(Token::Text(decode_entities(&rest[..end])));
            }
            if let Some(body) = rest.strip_prefix("<!--") {
                self.pos += 4 + body.find("-->").map_or(body.len(), |i| i + 3);
                continue;
            }
            if let Some(body) = rest.strip_prefix("<![CDATA[") {
                let end = body.find("]]>").unwrap_or(body.len());
                self.pos += 9 + (end + 3).min(body.len());
                return Some(Token::Text(body[..end].to_owned()));
            }
            if rest.starts_with("<!") || rest.starts_with("<?") {
                self.pos += rest.find('>').map_or(rest.len(), |i| i + 1);
                continue;
            }
            if let Some(body) = rest.strip_prefix("</") {
                let end = body.find('>').unwrap_or(body.len());
                let name = body[..end]
                    .trim()
                    .split(|c: char| c.is_whitespace())
                    .next()
                    .unwrap_or("")
                    .to_ascii_lowercase();
                self.pos += 2 + (end + 1).min(body.len());
                return Some(Token::End(name));
            }
            let first = rest[1..].chars().next();
            if !first.is_some_and(|c| c.is_ascii_alphabetic()) {
                // A lone `<` is text.
                self.pos += 1;
                return Some(Token::Text("<".into()));
            }
            let (tag, closed, len) = parse_tag(rest);
            self.pos += len;
            if !closed && matches!(tag.name.as_str(), "script" | "style" | "title" | "textarea") {
                self.raw_until = Some(tag.name.clone());
            }
            return Some(Token::Start(tag, closed));
        }
    }
}

fn find_ci(hay: &str, needle: &str) -> Option<usize> {
    let lower = needle.to_ascii_lowercase();
    hay.as_bytes()
        .windows(needle.len())
        .position(|w| w.eq_ignore_ascii_case(lower.as_bytes()))
}

/// Parses `<name attr=value ...>` at the start of `s`. Returns the tag,
/// whether it closes itself, and its length in bytes.
fn parse_tag(s: &str) -> (Tag, bool, usize) {
    let bytes = s.as_bytes();
    let mut i = 1;
    let start = i;
    while i < bytes.len() && !bytes[i].is_ascii_whitespace() && bytes[i] != b'>' && bytes[i] != b'/'
    {
        i += 1;
    }
    let mut tag = Tag {
        name: s[start..i].to_ascii_lowercase(),
        attrs: HashMap::new(),
    };
    let mut closed = false;
    loop {
        while i < bytes.len() && bytes[i].is_ascii_whitespace() {
            i += 1;
        }
        if i >= bytes.len() {
            break;
        }
        match bytes[i] {
            b'>' => {
                i += 1;
                break;
            }
            b'/' => {
                closed = true;
                i += 1;
                continue;
            }
            _ => {}
        }
        closed = false;
        let name_start = i;
        while i < bytes.len()
            && !bytes[i].is_ascii_whitespace()
            && !matches!(bytes[i], b'=' | b'>' | b'/')
        {
            i += 1;
        }
        let name = s[name_start..i].to_ascii_lowercase();
        while i < bytes.len() && bytes[i].is_ascii_whitespace() {
            i += 1;
        }
        let mut value = String::new();
        if i < bytes.len() && bytes[i] == b'=' {
            i += 1;
            while i < bytes.len() && bytes[i].is_ascii_whitespace() {
                i += 1;
            }
            if i < bytes.len() && (bytes[i] == b'"' || bytes[i] == b'\'') {
                let quote = bytes[i];
                i += 1;
                let v_start = i;
                while i < bytes.len() && bytes[i] != quote {
                    i += 1;
                }
                value = decode_entities(&s[v_start..i]);
                i = (i + 1).min(bytes.len());
            } else {
                let v_start = i;
                while i < bytes.len() && !bytes[i].is_ascii_whitespace() && bytes[i] != b'>' {
                    i += 1;
                }
                value = decode_entities(&s[v_start..i]);
            }
        }
        if !name.is_empty() {
            tag.attrs.entry(name).or_insert(value);
        } else {
            // Past one whole character, never into the middle of one.
            i += 1;
            while i < bytes.len() && !s.is_char_boundary(i) {
                i += 1;
            }
        }
    }
    (tag, closed, i.min(s.len()))
}

/// Names of the characters U+00A0 to U+00FF, in order (HTML 4).
const LATIN1: [&str; 96] = [
    "nbsp", "iexcl", "cent", "pound", "curren", "yen", "brvbar", "sect", "uml", "copy", "ordf",
    "laquo", "not", "shy", "reg", "macr", "deg", "plusmn", "sup2", "sup3", "acute", "micro",
    "para", "middot", "cedil", "sup1", "ordm", "raquo", "frac14", "frac12", "frac34", "iquest",
    "Agrave", "Aacute", "Acirc", "Atilde", "Auml", "Aring", "AElig", "Ccedil", "Egrave", "Eacute",
    "Ecirc", "Euml", "Igrave", "Iacute", "Icirc", "Iuml", "ETH", "Ntilde", "Ograve", "Oacute",
    "Ocirc", "Otilde", "Ouml", "times", "Oslash", "Ugrave", "Uacute", "Ucirc", "Uuml", "Yacute",
    "THORN", "szlig", "agrave", "aacute", "acirc", "atilde", "auml", "aring", "aelig", "ccedil",
    "egrave", "eacute", "ecirc", "euml", "igrave", "iacute", "icirc", "iuml", "eth", "ntilde",
    "ograve", "oacute", "ocirc", "otilde", "ouml", "divide", "oslash", "ugrave", "uacute", "ucirc",
    "uuml", "yacute", "thorn", "yuml",
];

/// Other named characters that turn up in notes.
const NAMED: &[(&str, char)] = &[
    ("amp", '&'),
    ("lt", '<'),
    ("gt", '>'),
    ("quot", '"'),
    ("apos", '\''),
    ("ndash", '\u{2013}'),
    ("mdash", '\u{2014}'),
    ("lsquo", '\u{2018}'),
    ("rsquo", '\u{2019}'),
    ("sbquo", '\u{201A}'),
    ("ldquo", '\u{201C}'),
    ("rdquo", '\u{201D}'),
    ("bdquo", '\u{201E}'),
    ("bull", '\u{2022}'),
    ("hellip", '\u{2026}'),
    ("prime", '\u{2032}'),
    ("euro", '\u{20AC}'),
    ("trade", '\u{2122}'),
    ("larr", '\u{2190}'),
    ("uarr", '\u{2191}'),
    ("rarr", '\u{2192}'),
    ("darr", '\u{2193}'),
    ("harr", '\u{2194}'),
    ("minus", '\u{2212}'),
    ("le", '\u{2264}'),
    ("ge", '\u{2265}'),
    ("ne", '\u{2260}'),
    ("ensp", '\u{2002}'),
    ("emsp", '\u{2003}'),
    ("thinsp", '\u{2009}'),
    ("zwnj", '\u{200C}'),
    ("zwj", '\u{200D}'),
    ("lrm", '\u{200E}'),
    ("rlm", '\u{200F}'),
    ("oelig", '\u{0153}'),
    ("OElig", '\u{0152}'),
    ("scaron", '\u{0161}'),
    ("Scaron", '\u{0160}'),
    ("dagger", '\u{2020}'),
    ("Dagger", '\u{2021}'),
    ("permil", '\u{2030}'),
    ("lsaquo", '\u{2039}'),
    ("rsaquo", '\u{203A}'),
];

fn named(name: &str) -> Option<char> {
    if let Some(i) = LATIN1.iter().position(|n| *n == name) {
        return char::from_u32(0xA0 + i as u32);
    }
    NAMED.iter().find(|(n, _)| *n == name).map(|(_, c)| *c)
}

/// Resolves `&name;`, `&#n;` and `&#xh;`. Anything else stays as written.
pub(super) fn decode_entities(s: &str) -> String {
    if !s.contains('&') {
        return s.to_owned();
    }
    let mut out = String::with_capacity(s.len());
    let mut rest = s;
    while let Some(i) = rest.find('&') {
        out.push_str(&rest[..i]);
        rest = &rest[i..];
        let end = rest[1..]
            .find(|c: char| !(c.is_ascii_alphanumeric() || c == '#'))
            .map(|e| e + 1)
            .unwrap_or(rest.len());
        let name = &rest[1..end];
        let ch = if let Some(num) = name.strip_prefix('#') {
            let n = match num.strip_prefix(['x', 'X']) {
                Some(hex) => u32::from_str_radix(hex, 16).ok(),
                None => num.parse().ok(),
            };
            n.and_then(char::from_u32).filter(|c| *c != '\0')
        } else {
            named(name)
        };
        match ch {
            Some(c) => {
                out.push(c);
                rest = &rest[end..];
                if rest.starts_with(';') {
                    rest = &rest[1..];
                }
            }
            None => {
                out.push('&');
                rest = &rest[1..];
            }
        }
    }
    out.push_str(rest);
    out
}

// ------------------------------------------------------------- converter

/// A line prefix for a quote or a list item: `first` on the item's first
/// line, `rest` after that.
struct Prefix {
    first: Option<String>,
    rest: String,
}

enum Open {
    /// A tag that wrote nothing at its start.
    Plain,
    /// Inline formatting that wrote `marker` (written again at the end).
    Marker(&'static str),
    /// A link, with the output length at its start and its destination.
    Link(usize, String),
    Block,
    Quote,
    List,
    Item,
    Pre,
    /// An Evernote code block (`-en-codeblock`).
    CodeBlock,
    Table,
    Cell,
    Skip,
}

struct List {
    ordered: bool,
    next: u32,
    /// Evernote's own checklists: `--en-todo:true` on the list.
    todo: bool,
}

#[derive(Default)]
struct Table {
    rows: Vec<Vec<String>>,
}

struct Converter<'r> {
    resolve: &'r mut dyn Resolve,
    out: String,
    /// Table cells collect their own text.
    cells: Vec<String>,
    stack: Vec<(String, Open)>,
    prefixes: Vec<Prefix>,
    lists: Vec<List>,
    tables: Vec<Table>,
    /// Line breaks owed before the next text: 1 ends the line, 2 leaves a
    /// blank line.
    breaks: u8,
    /// Nothing written on the current line yet (after its prefixes).
    line_start: bool,
    space: bool,
    /// Inline markers to open before the next word.
    pending: Vec<&'static str>,
    pre: u32,
    skip: u32,
    title: Option<String>,
    in_title: bool,
    skipped: Skipped,
}

const BLOCKS: &[&str] = &[
    "p",
    "div",
    "section",
    "article",
    "header",
    "footer",
    "main",
    "aside",
    "nav",
    "center",
    "address",
    "figure",
    "figcaption",
    "dl",
    "dt",
    "dd",
    "form",
    "fieldset",
    "details",
    "summary",
    "en-note",
    "body",
    "html",
];

impl<'r> Converter<'r> {
    fn new(resolve: &'r mut dyn Resolve) -> Self {
        Converter {
            resolve,
            out: String::new(),
            cells: Vec::new(),
            stack: Vec::new(),
            prefixes: Vec::new(),
            lists: Vec::new(),
            tables: Vec::new(),
            breaks: 0,
            line_start: true,
            space: false,
            pending: Vec::new(),
            pre: 0,
            skip: 0,
            title: None,
            in_title: false,
            skipped: Skipped::default(),
        }
    }

    fn buf(&mut self) -> &mut String {
        self.cells.last_mut().unwrap_or(&mut self.out)
    }

    /// Paragraphs inside a list item are kept tight, as OneNote writes
    /// `<li><p>` for every item.
    fn block_gap(&self) -> u8 {
        let item = self.stack.iter().rev().find_map(|(_, o)| match o {
            Open::Item => Some(true),
            Open::Quote | Open::Cell | Open::Table | Open::List => Some(false),
            _ => None,
        });
        if item == Some(true) { 1 } else { 2 }
    }

    fn in_cell(&self) -> bool {
        !self.cells.is_empty()
    }

    fn block_break(&mut self, n: u8) {
        if self.buf().is_empty() {
            return;
        }
        self.breaks = self.breaks.max(n);
        self.space = false;
    }

    /// Writes owed line breaks and the prefixes of the new line.
    fn start_text(&mut self) {
        if self.in_cell() {
            if self.breaks > 0 && !self.buf().is_empty() {
                self.buf().push(' ');
            }
            self.breaks = 0;
            self.line_start = false;
            return;
        }
        if self.breaks > 0 || self.out.is_empty() {
            if !self.out.is_empty() {
                let quote = self.prefixes.iter().any(|p| p.rest.starts_with('>'));
                for i in 0..self.breaks {
                    self.out.push('\n');
                    if i + 1 < self.breaks {
                        // A blank line inside a quote keeps its `>`.
                        let mut line = String::new();
                        for p in &self.prefixes {
                            line.push_str(&p.rest);
                        }
                        let line = if quote { line.trim_end() } else { "" };
                        self.out.push_str(line);
                    }
                }
            }
            for p in &mut self.prefixes {
                let s = p.first.take().unwrap_or_else(|| p.rest.clone());
                self.out.push_str(&s);
            }
            self.breaks = 0;
            self.line_start = true;
            self.space = false;
        }
    }

    fn write_raw(&mut self, s: &str) {
        self.start_text();
        self.buf().push_str(s);
        self.line_start = false;
    }

    fn flush_pending(&mut self) {
        if self.space && !self.line_start {
            self.buf().push(' ');
        }
        self.space = false;
        let pending = std::mem::take(&mut self.pending);
        for m in pending {
            self.buf().push_str(m);
        }
    }

    fn text(&mut self, text: &str) {
        if self.in_title {
            self.title.get_or_insert_with(String::new).push_str(text);
            return;
        }
        if self.skip > 0 {
            return;
        }
        if self.pre > 0 {
            if text.is_empty() {
                return;
            }
            self.start_text();
            let t = text.replace('\u{a0}', " ");
            self.buf().push_str(&t);
            self.line_start = t.ends_with('\n');
            return;
        }
        for (i, word) in text
            .split(|c: char| c.is_whitespace() || c == '\u{a0}')
            .enumerate()
        {
            if i > 0 {
                self.space = true;
            }
            if word.is_empty() {
                continue;
            }
            self.start_text();
            self.flush_pending();
            let escaped = escape(word, self.line_start, self.in_cell());
            self.buf().push_str(&escaped);
            self.line_start = false;
        }
    }

    fn open_marker(&mut self, marker: &'static str) -> Open {
        self.pending.push(marker);
        Open::Marker(marker)
    }

    fn close_marker(&mut self, marker: &'static str) {
        if let Some(i) = self.pending.iter().rposition(|m| *m == marker) {
            // Nothing was written inside.
            self.pending.remove(i);
            return;
        }
        let trailing = self.buf().ends_with(' ');
        if trailing {
            self.buf().pop();
        }
        self.buf().push_str(marker);
        if trailing {
            self.space = true;
        }
    }

    fn token(&mut self, token: Token) {
        match token {
            Token::Text(t) => self.text(&t),
            Token::Start(tag, closed) => self.start(tag, closed),
            Token::End(name) => self.end(&name),
        }
    }

    fn start(&mut self, tag: Tag, closed: bool) {
        let name = tag.name.clone();
        if name == "title" && !closed {
            self.in_title = true;
            self.stack.push((name, Open::Plain));
            return;
        }
        if self.skip > 0 {
            if !closed && !is_void(&name) {
                self.stack.push((name, Open::Skip));
                self.skip += 1;
            }
            return;
        }
        if tag.style("display").as_deref() == Some("none") && !closed && !is_void(&name) {
            self.stack.push((name, Open::Skip));
            self.skip += 1;
            return;
        }
        let open = match name.as_str() {
            "head" | "script" | "style" | "noscript" | "template" | "xml" => {
                self.skip += 1;
                Open::Skip
            }
            // OneNote through Microsoft Graph: an attached file.
            "object" if tag.attr("data-attachment").is_some() => {
                match self.resolve.embed(&tag) {
                    Some(md) => {
                        self.start_text();
                        self.flush_pending();
                        self.buf().push_str(&md);
                        self.line_start = false;
                    }
                    None => self.skipped.missing += 1,
                }
                if closed {
                    Open::Plain
                } else {
                    self.skip += 1;
                    Open::Skip
                }
            }
            "object" | "embed" | "iframe" | "applet" | "video" | "audio" | "canvas" | "svg" => {
                self.skipped.unsupported.push(name.clone());
                self.skip += 1;
                Open::Skip
            }
            "en-crypt" => {
                self.skipped.encrypted += 1;
                self.skip += 1;
                Open::Skip
            }
            "br" => {
                if self.pre > 0 {
                    self.write_raw("\n");
                    self.line_start = true;
                } else if self.in_cell() {
                    self.space = true;
                } else if !self.line_start && self.breaks == 0 && !self.buf().is_empty() {
                    // Becomes a hard break only if text follows on this
                    // line; see `soft_breaks`.
                    self.buf().push_str("\\\n");
                    self.line_start = true;
                    let mut line = String::new();
                    for p in &self.prefixes {
                        line.push_str(&p.rest);
                    }
                    self.buf().push_str(&line);
                    self.space = false;
                }
                Open::Plain
            }
            "hr" => {
                self.block_break(2);
                self.write_raw("---");
                self.block_break(2);
                Open::Plain
            }
            "img" | "en-media" => {
                match self.resolve.embed(&tag) {
                    Some(md) => {
                        self.start_text();
                        self.flush_pending();
                        self.buf().push_str(&md);
                        self.line_start = false;
                    }
                    None => self.skipped.missing += 1,
                }
                Open::Plain
            }
            "en-todo" => {
                let checked = tag
                    .attr("checked")
                    .is_some_and(|v| v.eq_ignore_ascii_case("true"));
                self.todo_mark(checked);
                Open::Plain
            }
            "h1" | "h2" | "h3" | "h4" | "h5" | "h6" => {
                self.block_break(2);
                let level = name[1..].parse::<usize>().unwrap_or(1);
                if self.in_cell() {
                    Open::Block
                } else {
                    self.write_raw(&format!("{} ", "#".repeat(level)));
                    self.line_start = false;
                    Open::Block
                }
            }
            "blockquote" => {
                self.block_break(2);
                self.prefixes.push(Prefix {
                    first: None,
                    rest: "> ".into(),
                });
                Open::Quote
            }
            "ul" | "ol" => {
                self.block_break(if self.lists.is_empty() { 2 } else { 1 });
                let next = tag.attr("start").and_then(|s| s.parse().ok()).unwrap_or(1);
                let todo = tag.style("--en-todo").is_some_and(|v| v == "true");
                self.lists.push(List {
                    ordered: name == "ol",
                    next,
                    todo,
                });
                Open::List
            }
            "li" => {
                self.block_break(1);
                let (marker, width) = match self.lists.last_mut() {
                    Some(l) if l.ordered => {
                        let m = format!("{}. ", l.next);
                        l.next += 1;
                        let w = m.len();
                        (m, w)
                    }
                    Some(l) if l.todo => {
                        let checked = tag.style("--en-checked").is_some_and(|v| v == "true");
                        (if checked { "- [x] " } else { "- [ ] " }.to_owned(), 2)
                    }
                    // OneNote through Microsoft Graph: a To Do tag.
                    Some(_) if todo_tag(&tag).is_some() => {
                        let checked = todo_tag(&tag) == Some(true);
                        (if checked { "- [x] " } else { "- [ ] " }.to_owned(), 2)
                    }
                    _ => ("- ".to_owned(), 2),
                };
                self.prefixes.push(Prefix {
                    first: Some(marker),
                    rest: " ".repeat(width),
                });
                // An empty item still shows its marker.
                self.breaks = self.breaks.max(1);
                Open::Item
            }
            "pre" => {
                self.block_break(2);
                self.write_raw("```\n");
                self.line_start = true;
                self.pre += 1;
                Open::Pre
            }
            "table" => {
                self.block_break(2);
                self.tables.push(Table::default());
                Open::Table
            }
            "tr" => {
                if let Some(t) = self.tables.last_mut() {
                    t.rows.push(Vec::new());
                }
                Open::Plain
            }
            "td" | "th" => {
                self.cells.push(String::new());
                self.breaks = 0;
                self.space = false;
                Open::Cell
            }
            "a" => {
                let href = tag.attr("href").unwrap_or("").trim().to_owned();
                self.start_text();
                self.flush_pending();
                let at = self.buf().len();
                self.line_start = false;
                Open::Link(at, href)
            }
            "b" | "strong" => self.open_marker("**"),
            "i" | "em" | "cite" | "dfn" => self.open_marker("*"),
            "s" | "strike" | "del" => self.open_marker("~~"),
            "mark" => self.open_marker("=="),
            "code" | "kbd" | "samp" | "tt" if self.pre == 0 => self.open_marker("`"),
            "span" | "font" => {
                let bold = tag
                    .style("font-weight")
                    .is_some_and(|w| w == "bold" || w.parse::<u32>().is_ok_and(|n| n >= 600));
                let italic = tag.style("font-style").is_some_and(|s| s == "italic");
                let strike = tag
                    .style("text-decoration")
                    .is_some_and(|s| s.contains("line-through"));
                let highlight = tag.style("--en-highlight").is_some();
                match (bold, italic, strike, highlight) {
                    (true, _, _, _) => self.open_marker("**"),
                    (_, true, _, _) => self.open_marker("*"),
                    (_, _, true, _) => self.open_marker("~~"),
                    (_, _, _, true) => self.open_marker("=="),
                    _ => Open::Plain,
                }
            }
            n if BLOCKS.contains(&n) => {
                let code = tag
                    .style("-en-codeblock")
                    .or_else(|| tag.style("--en-codeblock"))
                    .is_some_and(|v| v == "true");
                if code && self.pre == 0 {
                    self.block_break(2);
                    self.write_raw("```\n");
                    self.line_start = true;
                    self.pre += 1;
                    Open::CodeBlock
                } else if self.pre > 0 {
                    // Lines of an Evernote code block.
                    if !self.line_start {
                        self.write_raw("\n");
                        self.line_start = true;
                    }
                    Open::Plain
                } else {
                    let n = self.block_gap();
                    self.block_break(n);
                    Open::Block
                }
            }
            _ => Open::Plain,
        };
        // OneNote through Microsoft Graph marks a To Do paragraph with
        // `data-tag="to-do"` (`to-do:completed` when ticked).
        if name != "li"
            && matches!(open, Open::Block)
            && let Some(checked) = todo_tag(&tag)
        {
            self.todo_mark(checked);
        }
        if closed || is_void(&name) {
            self.close(&name, open);
        } else {
            self.stack.push((name, open));
        }
    }

    /// Writes a task checkbox at the start of the line (`<en-todo>`, a
    /// To Do tag).
    fn todo_mark(&mut self, checked: bool) {
        let mark = if checked { "[x] " } else { "[ ] " };
        let in_item = matches!(self.stack.last(), Some((_, Open::Item)));
        if self.line_start || self.buf().is_empty() || self.breaks > 0 {
            // Lines of to-dos one after another stay one list.
            if !in_item && self.breaks > 0 && last_line(self.buf()).starts_with("- [") {
                self.breaks = 1;
            }
            if in_item {
                self.write_raw(mark);
            } else {
                self.write_raw(&format!("- {mark}"));
            }
            self.line_start = true;
        } else {
            self.write_raw(mark);
        }
    }

    fn end(&mut self, name: &str) {
        // Close up to the matching start tag; a stray end tag is ignored.
        let Some(pos) = self.stack.iter().rposition(|(n, _)| n == name) else {
            return;
        };
        // An end tag of an inline element does not close a list item or a
        // table cell left open before it.
        if !BLOCKS.contains(&name)
            && self.stack[pos + 1..]
                .iter()
                .any(|(_, o)| matches!(o, Open::Item | Open::Cell | Open::Table | Open::List))
        {
            return;
        }
        while self.stack.len() > pos {
            let (n, open) = self.stack.pop().expect("checked length");
            self.close(&n, open);
        }
    }

    fn close(&mut self, name: &str, open: Open) {
        match open {
            Open::Skip => self.skip = self.skip.saturating_sub(1),
            Open::Plain => {
                if name == "title" {
                    self.in_title = false;
                }
            }
            Open::Marker(m) => self.close_marker(m),
            Open::Link(at, href) => {
                let len = self.buf().len();
                let text = self.buf()[at.min(len)..].trim().to_owned();
                let dest = if href.is_empty() || href.starts_with('#') {
                    None
                } else {
                    let plain = unescape_text(&text);
                    self.resolve.link(&href, &plain)
                };
                if let Some(dest) = dest {
                    let shown = if text.is_empty() {
                        escape(&href, false, self.in_cell())
                    } else {
                        text
                    };
                    let buf = self.buf();
                    buf.truncate(at.min(len));
                    buf.push_str(&format!("[{shown}]({dest})"));
                    self.line_start = false;
                }
            }
            Open::Block => {
                let n = self.block_gap();
                self.block_break(n);
            }
            Open::Quote => {
                self.prefixes.pop();
                self.block_break(2);
            }
            Open::List => {
                self.lists.pop();
                self.block_break(if self.lists.is_empty() { 2 } else { 1 });
            }
            Open::Item => {
                if let Some(p) = self.prefixes.last()
                    && p.first.is_some()
                {
                    // Nothing was written: show the marker anyway.
                    self.start_text();
                }
                self.prefixes.pop();
                self.block_break(1);
            }
            Open::Pre | Open::CodeBlock => {
                self.pre = self.pre.saturating_sub(1);
                if !self.buf().ends_with('\n') {
                    self.buf().push('\n');
                }
                self.buf().push_str("```");
                self.line_start = false;
                self.block_break(2);
            }
            Open::Cell => {
                let cell = self.cells.pop().unwrap_or_default();
                let cell = cell.split_whitespace().collect::<Vec<_>>().join(" ");
                if let Some(row) = self.tables.last_mut().and_then(|t| t.rows.last_mut()) {
                    row.push(cell);
                } else {
                    self.text(&cell);
                }
            }
            Open::Table => {
                if let Some(table) = self.tables.pop() {
                    self.write_table(table);
                }
            }
        }
    }

    fn write_table(&mut self, table: Table) {
        let rows: Vec<Vec<String>> = table.rows.into_iter().filter(|r| !r.is_empty()).collect();
        if rows.is_empty() {
            return;
        }
        if self.in_cell() {
            // A table in a cell: its cells as text.
            let flat: Vec<String> = rows.into_iter().flatten().collect();
            self.text(&flat.join(" "));
            return;
        }
        let width = rows.iter().map(Vec::len).max().unwrap_or(1);
        self.block_break(2);
        let line = |cells: &[String]| {
            let mut s = String::from("|");
            for i in 0..width {
                let c = cells.get(i).map(String::as_str).unwrap_or("");
                s.push(' ');
                s.push_str(c);
                if !c.is_empty() {
                    s.push(' ');
                }
                s.push('|');
            }
            s
        };
        let mut lines = vec![line(&rows[0])];
        lines.push(format!("|{}", " --- |".repeat(width)));
        for row in &rows[1..] {
            lines.push(line(row));
        }
        for (i, l) in lines.iter().enumerate() {
            if i > 0 {
                self.breaks = 1;
            }
            self.write_raw(l);
        }
        self.block_break(2);
    }

    fn finish(mut self) -> Converted {
        while let Some((n, open)) = self.stack.pop() {
            self.close(&n, open);
        }
        let mut md = soft_breaks(&self.out);
        while md.ends_with('\n') || md.ends_with(' ') {
            md.pop();
        }
        if !md.is_empty() {
            md.push('\n');
        }
        Converted {
            markdown: md,
            title: self
                .title
                .map(|t| t.split_whitespace().collect::<Vec<_>>().join(" "))
                .filter(|t| !t.is_empty()),
            skipped: self.skipped,
        }
    }
}

/// The last line of `s` that has text.
fn last_line(s: &str) -> &str {
    s.trim_end().rsplit('\n').next().unwrap_or("")
}

/// Drops a hard break (`\` at the end of a line) that ends a paragraph or
/// the note, where it would show as a backslash.
fn soft_breaks(md: &str) -> String {
    let lines: Vec<&str> = md.split('\n').collect();
    let mut out = String::with_capacity(md.len());
    for (i, line) in lines.iter().enumerate() {
        let next_blank = lines
            .get(i + 1)
            .is_none_or(|n| n.trim_start_matches(['>', ' ']).is_empty());
        if line.ends_with('\\') && !line.ends_with("\\\\") && next_blank {
            out.push_str(&line[..line.len() - 1]);
        } else {
            out.push_str(line);
        }
        if i + 1 < lines.len() {
            out.push('\n');
        }
    }
    out
}

fn is_void(name: &str) -> bool {
    matches!(
        name,
        "br" | "hr"
            | "img"
            | "input"
            | "meta"
            | "link"
            | "col"
            | "area"
            | "base"
            | "wbr"
            | "source"
            | "param"
            | "en-todo"
            | "en-media"
    )
}

/// Escapes a word so Markdown shows it as written. `line_start` says that
/// it opens a line, where `#`, `>`, `-`, `+` and `1.` would start a block.
pub(super) fn escape(word: &str, line_start: bool, cell: bool) -> String {
    let mut out = String::with_capacity(word.len() + 2);
    let chars: Vec<char> = word.chars().collect();
    for (i, &c) in chars.iter().enumerate() {
        let prev = if i == 0 { None } else { Some(chars[i - 1]) };
        let next = chars.get(i + 1).copied();
        let esc = match c {
            '\\' | '*' | '`' | '[' | ']' | '<' => true,
            '|' => cell,
            '_' => {
                !(prev.is_some_and(char::is_alphanumeric)
                    && next.is_some_and(char::is_alphanumeric))
            }
            '~' | '=' => next == Some(c) || prev == Some(c),
            // `#` before a word would make a tag, or a heading at the start.
            '#' => i == 0,
            '>' | '+' => i == 0 && line_start,
            '-' => i == 0 && line_start && (chars.len() == 1 || next == Some('-')),
            '.' | ')' => line_start && i > 0 && chars[..i].iter().all(char::is_ascii_digit),
            '!' => next == Some('['),
            _ => false,
        };
        if esc {
            out.push('\\');
        }
        out.push(c);
    }
    out
}

/// Undoes [`escape`], for comparing a link's text with a title.
fn unescape_text(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c == '\\' {
            if let Some(n) = chars.next() {
                out.push(n);
            }
        } else if c != '*' && c != '`' {
            out.push(c);
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Plain;

    impl Resolve for Plain {
        fn embed(&mut self, tag: &Tag) -> Option<String> {
            tag.attr("src").map(|s| format!("![]({s})"))
        }
        fn link(&mut self, href: &str, _text: &str) -> Option<String> {
            Some(href.to_owned())
        }
    }

    fn md(html: &str) -> String {
        to_markdown(html, &mut Plain).markdown
    }

    #[test]
    fn damaged_html_never_panics() {
        let valid = "<div class=\"x\" id='y'>Café <b>bold</b> &amp; <a href=\"u\">l</a>\
            <img src=\"a.png\" width=3><table><tr><td>1</td></tr></table></div>";
        for input in crate::fuzz::inputs(valid.as_bytes(), 3000) {
            let _ = md(&String::from_utf8_lossy(&input));
        }
    }

    #[test]
    fn odd_attributes_never_split_a_character() {
        // An attribute without a name, then a character of two bytes.
        assert!(md("<a =\"x\"é>link</a>").contains("link"));
        assert!(md("<p =é ü>Café</p>").contains("Café"));
    }

    #[test]
    fn paragraphs_and_inline() {
        assert_eq!(
            md("<div>One <b>bold</b> and <i>it</i></div><div><br/></div><div>Two</div>"),
            "One **bold** and *it*\n\nTwo\n"
        );
        assert_eq!(md("<p><b> spaced </b>word</p>"), "**spaced** word\n");
        assert_eq!(md("<p><b></b>x</p>"), "x\n");
        assert_eq!(
            md(
                "<span style=\"font-weight: bold;\">B</span> <span style='text-decoration:line-through'>s</span>"
            ),
            "**B** ~~s~~\n"
        );
    }

    #[test]
    fn headings_lists_quotes() {
        assert_eq!(md("<h2>Title</h2><p>x</p>"), "## Title\n\nx\n");
        assert_eq!(
            md("<ul><li>a</li><li>b<ol><li>c</li><li>d</li></ol></li></ul>"),
            "- a\n- b\n  1. c\n  2. d\n"
        );
        assert_eq!(
            md("<blockquote><p>a</p><p>b</p></blockquote>"),
            "> a\n>\n> b\n"
        );
    }

    #[test]
    fn todos() {
        assert_eq!(
            md("<div><en-todo checked=\"true\"/>done</div><div><en-todo/>open</div>"),
            "- [x] done\n- [ ] open\n"
        );
        assert_eq!(
            md(
                "<ul style=\"--en-todo:true;\"><li style=\"--en-checked:true;\">a</li><li style=\"--en-checked:false;\">b</li></ul>"
            ),
            "- [x] a\n- [ ] b\n"
        );
    }

    #[test]
    fn breaks_tables_code() {
        assert_eq!(md("<p>a<br>b<br></p>"), "a\\\nb\n");
        assert_eq!(
            md(
                "<table><tr><th>A</th><th>B</th></tr><tr><td>1|2</td><td><p>x</p><p>y</p></td></tr></table>"
            ),
            "| A | B |\n| --- | --- |\n| 1\\|2 | x y |\n"
        );
        assert_eq!(
            md("<pre>let a = *b;\n  c</pre>"),
            "```\nlet a = *b;\n  c\n```\n"
        );
        assert_eq!(
            md("<div style=\"-en-codeblock:true;\"><div>fn a()</div><div>  b</div></div>"),
            "```\nfn a()\n  b\n```\n"
        );
    }

    #[test]
    fn escaping_entities_links() {
        assert_eq!(
            md("<p># not a heading, *x* &amp; &nbsp;&eacute;</p>"),
            "\\# not a heading, \\*x\\* & é\n"
        );
        assert_eq!(md("<p>snake_case _x_</p>"), "snake_case \\_x\\_\n");
        assert_eq!(md("<p>1. not a list</p>"), "1\\. not a list\n");
        assert_eq!(
            md("<p>See <a href=\"https://example.org/a b\">the <b>site</b></a>.</p>"),
            "See [the **site**](https://example.org/a b).\n"
        );
        assert_eq!(md("<p><img src=\"a.png\"></p>"), "![](a.png)\n");
    }

    #[test]
    fn office_markup_and_skipped() {
        let html = "<html><head><title>Page  one</title><style>p{}</style></head>\
            <body><!--[if gte vml 1]><v:shape/><![endif]--><![if !vml]><p class=MsoNormal>Hi<o:p></o:p></p><![endif]>\
            <en-crypt>abc</en-crypt><object data=x></object><script>alert(1)</script></body></html>";
        let c = to_markdown(html, &mut Plain);
        assert_eq!(c.markdown, "Hi\n");
        assert_eq!(c.title.as_deref(), Some("Page one"));
        assert_eq!(c.skipped.encrypted, 1);
        assert_eq!(c.skipped.unsupported, vec!["object".to_owned()]);
    }

    #[test]
    fn arabic_text_is_kept() {
        assert_eq!(
            md("<div dir=\"rtl\">مرحبا بالعالم</div>"),
            "مرحبا بالعالم\n"
        );
    }

    #[test]
    fn onenote_graph_to_dos_and_attachments() {
        assert_eq!(
            md(
                "<p data-tag=\"to-do\">Buy milk</p><p data-tag=\"to-do:completed\">Call</p><p>Text</p>"
            ),
            "- [ ] Buy milk\n- [x] Call\n\nText\n"
        );
        assert_eq!(
            md("<ul><li data-tag=\"to-do:completed\">a</li><li>b</li></ul>"),
            "- [x] a\n- b\n"
        );
        assert_eq!(
            md(
                "<p>See <object data-attachment=\"a.pdf\" src=\"x\" type=\"application/pdf\" /></p>"
            ),
            "See ![](x)\n"
        );
    }
}
