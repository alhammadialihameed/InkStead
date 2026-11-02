// SPDX-License-Identifier: GPL-3.0-or-later

//! Web pages (DOC-12): a simple reader view of an HTML page as text blocks,
//! its metadata, and Markdown from those blocks. The apps run Readability
//! in their web view and hand the core either the reader HTML or the
//! printed PDF; this module only needs to cope with clean-ish HTML.

use crate::epub::html::{Node, decode_entities, walk};

/// Kind of a block of reader text.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BlockKind {
    /// `h1` to `h6`.
    Heading(u8),
    Paragraph,
    ListItem,
    Quote,
    /// A small line such as the byline.
    Meta,
    /// A table row: the cells separated by tabs (Office import, DOC-11).
    Cells,
    /// The next block starts a new page (a slide or a sheet).
    PageBreak,
}

/// One block of reader text: whitespace collapsed, no markup.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Block {
    pub kind: BlockKind,
    pub text: String,
}

/// What the reader view found in a page.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct WebPage {
    pub title: String,
    pub author: Option<String>,
    /// As given by the page (usually ISO 8601).
    pub published: Option<String>,
    pub rtl: bool,
    pub blocks: Vec<Block>,
}

/// Elements whose content is never reader text.
const SKIP: &[&str] = &[
    "head", "script", "style", "noscript", "nav", "header", "footer", "aside", "form", "svg",
    "iframe", "button", "select", "textarea", "template", "menu", "dialog",
];

/// Block elements: they end the current block.
const BLOCKS: &[&str] = &[
    "p",
    "div",
    "section",
    "article",
    "main",
    "br",
    "hr",
    "table",
    "tr",
    "td",
    "th",
    "ul",
    "ol",
    "dl",
    "dt",
    "dd",
    "pre",
    "figure",
    "figcaption",
    "body",
    "html",
    "address",
    "details",
    "summary",
];

/// The part of the page inside the first `<article>`, else `<main>`,
/// else the whole page.
fn main_part(html: &str) -> &str {
    let lower = html.to_ascii_lowercase();
    for tag in ["article", "main"] {
        let open = format!("<{tag}");
        let close = format!("</{tag}>");
        if let Some(start) = find_tag(&lower, &open)
            && let Some(end) = lower.rfind(&close)
            && end > start
        {
            let text = &html[start..end];
            if crate::epub::html::to_text(text).split_whitespace().count() >= 30 {
                return text;
            }
        }
    }
    html
}

/// Position of `<name` followed by whitespace or `>` (not `<mainframe`).
fn find_tag(lower: &str, open: &str) -> Option<usize> {
    let mut from = 0;
    while let Some(p) = lower[from..].find(open) {
        let at = from + p;
        let next = lower[at + open.len()..].chars().next();
        if matches!(next, Some(c) if c == '>' || c.is_whitespace()) {
            return Some(at);
        }
        from = at + open.len();
    }
    None
}

fn meta_content(html: &str, keys: &[&str]) -> Option<String> {
    let mut found = None;
    walk(html, |node| match node {
        Node::Text(_) => {}
        Node::Tag(tag) => {
            if found.is_some() || tag.name != "meta" || tag.closing {
                return;
            }
            let key = tag
                .attr("property")
                .or_else(|| tag.attr("name"))
                .or_else(|| tag.attr("itemprop"))
                .unwrap_or_default()
                .to_ascii_lowercase();
            if keys.contains(&key.as_str())
                && let Some(c) = tag.attr("content").filter(|c| !c.trim().is_empty())
            {
                found = Some(collapse(&c));
            }
        }
    });
    found
}

fn collapse(s: &str) -> String {
    s.split_whitespace().collect::<Vec<_>>().join(" ")
}

/// Reads a page: title, byline, date, direction and the reader blocks.
pub fn read_page(html: &str) -> WebPage {
    let mut page = WebPage {
        title: meta_content(html, &["og:title", "twitter:title"]).unwrap_or_default(),
        author: meta_content(html, &["author", "article:author", "byl", "parsely-author"]),
        published: meta_content(
            html,
            &[
                "article:published_time",
                "datepublished",
                "date",
                "dc.date",
                "pubdate",
            ],
        ),
        ..WebPage::default()
    };
    // <title> and <html dir/lang>.
    let mut in_title = false;
    let mut title = String::new();
    walk(html, |node| match node {
        Node::Text(t) => {
            if in_title {
                title.push_str(t);
            }
        }
        Node::Tag(tag) => match tag.name.as_str() {
            "title" => in_title = !tag.closing,
            "html" if !tag.closing => {
                let dir = tag.attr("dir").unwrap_or_default().to_ascii_lowercase();
                let lang = tag.attr("lang").unwrap_or_default().to_ascii_lowercase();
                page.rtl = dir == "rtl"
                    || ["ar", "he", "fa", "ur"]
                        .iter()
                        .any(|l| lang == *l || lang.starts_with(&format!("{l}-")));
            }
            _ => {}
        },
    });
    if page.title.is_empty() {
        page.title = collapse(&decode_entities(&title));
    }
    page.blocks = blocks(main_part(html));
    if page.title.is_empty()
        && let Some(h) = page
            .blocks
            .iter()
            .find(|b| matches!(b.kind, BlockKind::Heading(_)))
    {
        page.title = h.text.clone();
    }
    if page.published.is_none() {
        walk(html, |node| match node {
            Node::Text(_) => {}
            Node::Tag(tag) => {
                if page.published.is_none() && tag.name == "time" && !tag.closing {
                    page.published = tag.attr("datetime").filter(|d| !d.is_empty());
                }
            }
        });
    }
    // The title often repeats as the first heading.
    if let Some(first) = page.blocks.first()
        && matches!(first.kind, BlockKind::Heading(_))
        && first.text == page.title
    {
        page.blocks.remove(0);
    }
    page
}

/// The reader blocks of an HTML fragment.
pub fn blocks(html: &str) -> Vec<Block> {
    let mut out: Vec<Block> = Vec::new();
    let mut text = String::new();
    let mut kind = BlockKind::Paragraph;
    let mut skip: Vec<String> = Vec::new();
    let mut quote = 0u32;
    let mut list = 0u32;
    let mut pre = false;

    fn flush(out: &mut Vec<Block>, text: &mut String, kind: BlockKind) {
        let t = collapse(&decode_entities(text));
        text.clear();
        if !t.is_empty() {
            out.push(Block { kind, text: t });
        }
    }

    walk(html, |node| match node {
        Node::Text(t) => {
            if skip.is_empty() {
                text.push_str(t);
            }
        }
        Node::Tag(tag) => {
            let name = tag.name.as_str();
            if let Some(top) = skip.last() {
                if tag.closing && name == top {
                    skip.pop();
                } else if !tag.closing && !tag.self_closing && SKIP.contains(&name) {
                    skip.push(name.to_owned());
                }
                return;
            }
            if SKIP.contains(&name) && !tag.closing && !tag.self_closing {
                skip.push(name.to_owned());
                return;
            }
            let base = if quote > 0 {
                BlockKind::Quote
            } else if list > 0 {
                BlockKind::ListItem
            } else {
                BlockKind::Paragraph
            };
            match name {
                "h1" | "h2" | "h3" | "h4" | "h5" | "h6" => {
                    flush(&mut out, &mut text, kind);
                    kind = if tag.closing {
                        base
                    } else {
                        BlockKind::Heading(name[1..].parse().unwrap_or(2))
                    };
                }
                "blockquote" => {
                    flush(&mut out, &mut text, kind);
                    if tag.closing {
                        quote = quote.saturating_sub(1);
                    } else {
                        quote += 1;
                    }
                    kind = if quote > 0 { BlockKind::Quote } else { base };
                }
                "ul" | "ol" => {
                    flush(&mut out, &mut text, kind);
                    if tag.closing {
                        list = list.saturating_sub(1);
                    } else {
                        list += 1;
                    }
                    kind = if quote > 0 {
                        BlockKind::Quote
                    } else {
                        BlockKind::Paragraph
                    };
                }
                "li" => {
                    flush(&mut out, &mut text, kind);
                    kind = if tag.closing {
                        base
                    } else {
                        BlockKind::ListItem
                    };
                }
                "pre" => {
                    flush(&mut out, &mut text, kind);
                    pre = !tag.closing;
                    kind = base;
                }
                "img" if !tag.closing => {
                    if let Some(alt) = tag.attr("alt").filter(|a| !a.trim().is_empty()) {
                        text.push_str(&format!(" {} ", alt.trim()));
                    }
                }
                n if BLOCKS.contains(&n) => {
                    if pre && n == "br" {
                        text.push('\n');
                        return;
                    }
                    flush(&mut out, &mut text, kind);
                    if !matches!(kind, BlockKind::Heading(_)) {
                        kind = match kind {
                            BlockKind::ListItem => BlockKind::ListItem,
                            _ => base,
                        };
                    }
                }
                _ => {}
            }
        }
    });
    flush(&mut out, &mut text, kind);
    out
}

fn md_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for (i, c) in s.chars().enumerate() {
        if matches!(c, '*' | '_' | '`' | '[' | ']' | '<' | '\\')
            || (i == 0 && matches!(c, '#' | '>' | '-' | '+'))
        {
            out.push('\\');
        }
        out.push(c);
    }
    out
}

/// Markdown for "Also save as markdown": the title, a source line and the
/// blocks.
pub fn to_markdown(page: &WebPage, url: &str) -> String {
    let mut out = String::new();
    out.push_str(&format!("# {}\n\n", md_escape(&page.title)));
    let mut meta = vec![format!("<{url}>")];
    if let Some(a) = &page.author {
        meta.insert(0, md_escape(a));
    }
    out.push_str(&format!("{}\n\n", meta.join(" · ")));
    let mut prev_list = false;
    for b in &page.blocks {
        let is_list = b.kind == BlockKind::ListItem;
        if prev_list && !is_list {
            out.push('\n');
        }
        match b.kind {
            BlockKind::Heading(level) => {
                let level = level.clamp(1, 5) + 1;
                out.push_str(&format!(
                    "{} {}\n\n",
                    "#".repeat(level as usize),
                    md_escape(&b.text)
                ));
            }
            BlockKind::Paragraph => out.push_str(&format!("{}\n\n", md_escape(&b.text))),
            BlockKind::ListItem => out.push_str(&format!("- {}\n", md_escape(&b.text))),
            BlockKind::Quote => out.push_str(&format!("> {}\n\n", md_escape(&b.text))),
            BlockKind::Meta => out.push_str(&format!("*{}*\n\n", md_escape(&b.text))),
            BlockKind::Cells => {
                let cells: Vec<String> = b.text.split('\t').map(md_escape).collect();
                out.push_str(&format!("{}\n\n", cells.join(" · ")));
            }
            BlockKind::PageBreak => {}
        }
        prev_list = is_list;
    }
    let trimmed = out.trim_end();
    format!("{trimmed}\n")
}

#[cfg(test)]
mod tests {
    use super::*;

    const PAGE: &str = r#"<!doctype html><html lang="en"><head><title>Cells &amp; life</title>
        <meta name="author" content="A. Writer"><meta property="article:published_time" content="2026-10-01T08:00:00Z">
        <script>var x = "<p>no</p>";</script></head><body><nav><a href="/">Home</a> Menu</nav>
        <article><h1>Cells &amp; life</h1><p>The cell is the <b>smallest</b> unit of life. It has a membrane, a nucleus and many small parts that work together.</p>
        <h2>Parts</h2><ul><li>Membrane</li><li>Nucleus</li></ul><blockquote><p>Omnis cellula e cellula.</p></blockquote>
        <p>Every cell comes from another cell, which is the basis of the cell theory taught in schools.</p></article>
        <footer>Copyright</footer></body></html>"#;

    #[test]
    fn reads_the_article() {
        let page = read_page(PAGE);
        assert_eq!(page.title, "Cells & life");
        assert_eq!(page.author.as_deref(), Some("A. Writer"));
        assert_eq!(page.published.as_deref(), Some("2026-10-01T08:00:00Z"));
        assert!(!page.rtl);
        let kinds: Vec<BlockKind> = page.blocks.iter().map(|b| b.kind).collect();
        assert_eq!(
            kinds,
            vec![
                BlockKind::Paragraph,
                BlockKind::Heading(2),
                BlockKind::ListItem,
                BlockKind::ListItem,
                BlockKind::Quote,
                BlockKind::Paragraph
            ]
        );
        assert!(
            page.blocks[0]
                .text
                .starts_with("The cell is the smallest unit")
        );
        let all: String = page.blocks.iter().map(|b| b.text.clone()).collect();
        assert!(!all.contains("Menu") && !all.contains("Copyright") && !all.contains("var x"));
        let md = to_markdown(&page, "https://example.org/cells");
        assert!(md.starts_with("# Cells & life\n\nA. Writer · <https://example.org/cells>\n\n"));
        assert!(md.contains("## Parts\n\n- Membrane\n- Nucleus\n\n> Omnis cellula e cellula.\n"));
    }

    #[test]
    fn detects_right_to_left() {
        let page = read_page(
            r#"<html lang="ar"><head><title>خلية</title></head><body><p>الخلية هي أصغر وحدة في الحياة.</p></body></html>"#,
        );
        assert!(page.rtl);
        assert_eq!(page.title, "خلية");
        assert_eq!(page.blocks.len(), 1);
    }
}
