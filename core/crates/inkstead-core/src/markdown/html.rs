// SPDX-License-Identifier: GPL-3.0-or-later

//! The reading view: a note as an HTML fragment (no `<html>` wrapper). The
//! apps wrap it with their own CSS from the design tokens and show it in a
//! web view with JavaScript off.
//!
//! - Wikilinks and links to notes become `inkstead://open?path=<item path>`
//!   (with `&anchor=<heading>` for `[[Note#Heading]]`), class
//!   `internal-link`. A link to a missing note becomes
//!   `inkstead://open?create=<name>`, class `internal-link unresolved`.
//! - Tags become `<a class="tag" href="inkstead://tag/a/b">#a/b</a>`.
//! - Images in the library get `file://` URLs; `![[photo.png|300]]` sets the
//!   width (`300x200` both sizes).
//! - `![[Note]]` and `![[Note#Heading]]` show that note or section inside a
//!   `div.embed-note`, three levels deep at most; a cycle gives
//!   `div.embed-note.embed-cycle`.
//! - Raw HTML is shown as text, front matter is left out (the apps show it
//!   as a properties block).
//! - Obsidian block ids (` ^id` at the end of a paragraph, or a paragraph
//!   that is only `^id`) are not shown; they become an empty
//!   `<a class="block-id" id="^id"></a>` so `#^id` can scroll to them.

use std::path::Path;

use comrak::Arena;
use comrak::nodes::{AstNode, NodeValue};

use super::links::has_scheme;
use super::props::front_matter;
use super::{find_tags, options, parse};
use crate::paths::{self, resolve_relative};
use crate::resolve::Resolver;
use crate::text::{fold, percent_decode, percent_encode};

const IMAGE_EXTENSIONS: &[&str] = &[
    "avif", "bmp", "gif", "jpeg", "jpg", "png", "svg", "webp", "heic",
];
const MAX_EMBED_DEPTH: usize = 3;

/// What the renderer needs from the library.
pub struct HtmlContext<'a> {
    /// Absolute path of the library root, for `file://` URLs.
    pub root: &'a Path,
    pub resolver: &'a Resolver,
    /// Reads a note's text by item path, for embeds.
    pub read_note: &'a dyn Fn(&str) -> Option<String>,
}

pub(crate) fn escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '&' => out.push_str("&amp;"),
            '<' => out.push_str("&lt;"),
            '>' => out.push_str("&gt;"),
            '"' => out.push_str("&quot;"),
            '\'' => out.push_str("&#39;"),
            c => out.push(c),
        }
    }
    out
}

fn query(s: &str) -> String {
    percent_encode(s, b"")
}

fn open_url(path: &str, anchor: Option<&str>) -> String {
    let mut url = format!("inkstead://open?path={}", query(path));
    if let Some(a) = anchor.filter(|a| !a.is_empty()) {
        url.push_str("&anchor=");
        url.push_str(&query(a));
    }
    url
}

fn create_url(name: &str) -> String {
    format!("inkstead://open?create={}", query(name))
}

fn tag_url(tag: &str) -> String {
    format!("inkstead://tag/{}", percent_encode(tag, b"/"))
}

fn file_url(root: &Path, item: &str) -> String {
    let abs = paths::fs_path(root, item);
    let s = abs.to_string_lossy().replace('\\', "/");
    let s = if s.starts_with('/') {
        s
    } else {
        format!("/{s}")
    };
    format!("file://{}", percent_encode(&s, b"/:"))
}

fn is_image(path: &str) -> bool {
    paths::split_ext(paths::name(path))
        .1
        .is_some_and(|e| IMAGE_EXTENSIONS.contains(&e.to_ascii_lowercase().as_str()))
}

fn text_of<'a>(node: &'a AstNode<'a>) -> String {
    let mut out = String::new();
    for d in node.descendants() {
        if let NodeValue::Text(t) = &d.data().value {
            out.push_str(t);
        }
    }
    out
}

fn in_code_or_link<'a>(node: &'a AstNode<'a>) -> bool {
    node.ancestors().skip(1).any(|a| {
        matches!(
            a.data().value,
            NodeValue::Link(_) | NodeValue::Image(_) | NodeValue::WikiLink(_) | NodeValue::Code(_)
        )
    })
}

/// The part of a note from the heading `anchor` to the next heading of the
/// same or a higher level, or `None` when there is no such heading.
fn section(text: &str, anchor: &str) -> Option<String> {
    let want = fold(anchor.trim());
    let mut level = 0;
    let mut out = String::new();
    let mut fence = false;
    for line in text.split_inclusive('\n') {
        let trimmed = line.trim_start();
        if trimmed.starts_with("```") || trimmed.starts_with("~~~") {
            fence = !fence;
        }
        let hashes = trimmed.len() - trimmed.trim_start_matches('#').len();
        let is_heading = !fence
            && (1..=6).contains(&hashes)
            && trimmed[hashes..].starts_with([' ', '\t', '\n', '\r']);
        if level > 0 {
            if is_heading && hashes <= level {
                break;
            }
            out.push_str(line);
        } else if is_heading {
            let title = trimmed[hashes..].trim().trim_end_matches('#').trim();
            let plain: String = title
                .chars()
                .filter(|c| !matches!(c, '*' | '_' | '`' | '=' | '~'))
                .collect();
            if fold(&plain.split_whitespace().collect::<Vec<_>>().join(" ")) == want {
                level = hashes;
                out.push_str(line);
            }
        }
    }
    (level > 0).then_some(out)
}

/// Renders the note `note_path` with text `text` for the reading view.
pub fn to_html(text: &str, note_path: &str, ctx: &HtmlContext<'_>) -> String {
    render(text, note_path, ctx, &mut vec![note_path.to_owned()])
}

/// `^id` with an id of ASCII letters, digits and `-`.
fn block_id(s: &str) -> Option<&str> {
    let id = s.strip_prefix('^')?;
    (!id.is_empty() && id.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-')).then_some(id)
}

fn block_id_anchor(id: &str) -> String {
    format!("<a class=\"block-id\" id=\"^{}\"></a>", escape(id))
}

/// Hides block ids: the last text of a paragraph ending in ` ^id`, or a
/// line that is only `^id` (on its own or after a line break).
fn hide_block_ids<'a>(arena: &'a Arena<'a>, root: &'a AstNode<'a>) {
    let paragraphs: Vec<_> = root
        .descendants()
        .filter(|n| matches!(n.data().value, NodeValue::Paragraph))
        .collect();
    for para in paragraphs {
        let Some(last) = para.last_child() else {
            continue;
        };
        let NodeValue::Text(t) = last.data().value.clone() else {
            continue;
        };
        let trimmed = t.trim_end();
        let (before, candidate) = match trimmed.rfind(char::is_whitespace) {
            Some(i) => (&trimmed[..i], trimmed[i..].trim_start()),
            None => ("", trimmed),
        };
        let Some(id) = block_id(candidate) else {
            continue;
        };
        let line_start = before.is_empty()
            && last.previous_sibling().is_none_or(|p| {
                matches!(p.data().value, NodeValue::SoftBreak | NodeValue::LineBreak)
            });
        let after_space = trimmed.len() > candidate.len();
        if !(after_space || line_start) {
            continue;
        }
        let anchor = arena.alloc(AstNode::from(NodeValue::Raw(block_id_anchor(id))));
        if before.trim().is_empty() && line_start {
            // The id on a line of its own: drop the line (and its break).
            if let Some(prev) = last.previous_sibling() {
                prev.detach();
            }
            last.detach();
            if para.first_child().is_none() {
                para.insert_before(anchor);
                para.detach();
                continue;
            }
        } else {
            last.data_mut().value = NodeValue::Text(before.trim_end().to_owned().into());
        }
        para.append(anchor);
    }
}

fn render(text: &str, note_path: &str, ctx: &HtmlContext<'_>, stack: &mut Vec<String>) -> String {
    let arena = Arena::new();
    let root = parse(&arena, text);
    hide_block_ids(&arena, root);
    let nodes: Vec<_> = root.descendants().collect();
    for node in nodes {
        let value = node.data().value.clone();
        match value {
            NodeValue::FrontMatter(_) => node.detach(),
            NodeValue::WikiLink(w) => {
                let label = text_of(node);
                let html = wikilink_html(&w.url, w.embed, &label, note_path, ctx, stack);
                for child in node.children().collect::<Vec<_>>() {
                    child.detach();
                }
                node.data_mut().value = NodeValue::Raw(html);
            }
            NodeValue::Link(mut l) => {
                if l.url.is_empty() || l.url.starts_with('#') || has_scheme(&l.url) {
                    continue;
                }
                let (path, anchor) = match l.url.find('#') {
                    Some(i) => (
                        percent_decode(&l.url[..i]),
                        Some(percent_decode(&l.url[i + 1..])),
                    ),
                    None => (percent_decode(&l.url), None),
                };
                l.url = match ctx.resolver.resolve(&path, note_path) {
                    Some(found) => open_url(&found, anchor.as_deref()),
                    None => {
                        let name = path.strip_suffix(".md").unwrap_or(&path);
                        create_url(name)
                    }
                };
                node.data_mut().value = NodeValue::Link(l);
            }
            NodeValue::Image(mut l) => {
                if l.url.is_empty() || has_scheme(&l.url) {
                    continue;
                }
                let path = percent_decode(&l.url);
                let found = resolve_relative(paths::parent(note_path), &path)
                    .filter(|p| ctx.resolver.contains(p))
                    .or_else(|| ctx.resolver.resolve(&path, note_path));
                if let Some(found) = found {
                    l.url = file_url(ctx.root, &found);
                    node.data_mut().value = NodeValue::Image(l);
                }
            }
            NodeValue::Text(t) if !in_code_or_link(node) => {
                let tags = find_tags(&t, 0..t.len());
                if tags.is_empty() {
                    continue;
                }
                let mut last = 0;
                for r in tags {
                    if r.start > last {
                        node.insert_before(arena.alloc(AstNode::from(NodeValue::Text(
                            t[last..r.start].to_owned().into(),
                        ))));
                    }
                    let tag = &t[r.start + 1..r.end];
                    let html = format!(
                        "<a class=\"tag\" href=\"{}\">#{}</a>",
                        escape(&tag_url(tag)),
                        escape(tag)
                    );
                    node.insert_before(arena.alloc(AstNode::from(NodeValue::Raw(html))));
                    last = r.end;
                }
                if last < t.len() {
                    node.insert_before(
                        arena.alloc(AstNode::from(NodeValue::Text(t[last..].to_owned().into()))),
                    );
                }
                node.detach();
            }
            _ => {}
        }
    }
    let mut out = String::new();
    let _ = comrak::format_html(root, &options(), &mut out);
    out
}

fn image_size(alias: &str) -> Option<(u32, Option<u32>)> {
    let (w, h) = match alias.split_once('x') {
        Some((w, h)) => (w, Some(h)),
        None => (alias, None),
    };
    let w = w.trim().parse().ok()?;
    let h = match h {
        Some(h) => Some(h.trim().parse().ok()?),
        None => None,
    };
    Some((w, h))
}

fn wikilink_html(
    url: &str,
    embed: bool,
    label: &str,
    note_path: &str,
    ctx: &HtmlContext<'_>,
    stack: &mut Vec<String>,
) -> String {
    let (target, anchor) = match url.find('#') {
        Some(i) => (url[..i].trim(), Some(url[i + 1..].trim())),
        None => (url.trim(), None),
    };
    let resolved = ctx.resolver.resolve(target, note_path);
    let shown = if label.is_empty() || label == url {
        match anchor {
            Some(a) if target.is_empty() => a.to_owned(),
            Some(a) => format!("{target} > {a}"),
            None => target.to_owned(),
        }
    } else {
        label.to_owned()
    };
    let Some(path) = resolved else {
        let class = if embed {
            "internal-link unresolved embed-missing"
        } else {
            "internal-link unresolved"
        };
        return format!(
            "<a class=\"{class}\" href=\"{}\">{}</a>",
            escape(&create_url(target)),
            escape(if embed { target } else { &shown })
        );
    };
    if embed && is_image(&path) {
        let alt = paths::name(&path);
        let mut size = String::new();
        if label != url
            && let Some((w, h)) = image_size(label)
        {
            size = format!(" width=\"{w}\"");
            if let Some(h) = h {
                size.push_str(&format!(" height=\"{h}\""));
            }
        }
        return format!(
            "<img class=\"embed-image\" src=\"{}\" alt=\"{}\"{size} />",
            escape(&file_url(ctx.root, &path)),
            escape(alt)
        );
    }
    let link = format!(
        "<a class=\"internal-link\" href=\"{}\">{}</a>",
        escape(&open_url(&path, anchor)),
        escape(&shown)
    );
    if !embed || !path.ends_with(".md") || stack.len() > MAX_EMBED_DEPTH {
        return link;
    }
    if stack.contains(&path) {
        return format!(
            "<div class=\"embed-note embed-cycle\" data-path=\"{}\">{}</div>",
            escape(&path),
            link
        );
    }
    let Some(text) = (ctx.read_note)(&path) else {
        return link;
    };
    let body = match front_matter(&text) {
        Some((_, block)) => text[block.end..].to_owned(),
        None => text,
    };
    let body = match anchor.filter(|a| !a.starts_with('^')) {
        Some(a) => match section(&body, a) {
            Some(s) => s,
            None => return link,
        },
        None => body,
    };
    stack.push(path.clone());
    let inner = render(&body, &path, ctx, stack);
    stack.pop();
    format!(
        "<div class=\"embed-note\" data-path=\"{}\"><div class=\"embed-title\">{}</div>{}</div>",
        escape(&path),
        link,
        inner
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ctx_render(text: &str) -> String {
        let resolver = Resolver::new(["Notes/Cells.md", "Notes/A.md", "img/photo.png", "Loop.md"]);
        let read = |p: &str| -> Option<String> {
            match p {
                "Notes/Cells.md" => Some(
                    "---\nx: 1\n---\n# Cells\nIntro\n## Membrane\nThin\n## Core\nDense\n".into(),
                ),
                "Loop.md" => Some("![[Loop]]".into()),
                _ => None,
            }
        };
        let ctx = HtmlContext {
            root: Path::new("/lib"),
            resolver: &resolver,
            read_note: &read,
        };
        to_html(text, "Notes/A.md", &ctx)
    }

    #[test]
    fn reading_view() {
        let html = ctx_render(
            "---\ntitle: x\n---\nSee [[Cells#Membrane|the membrane]], [[Missing]] and [md](Cells.md).\n\n#bio/cell `#notag`\n\n![[photo.png|300x200]]\n\n![[Cells#Membrane]]\n\n<script>alert(1)</script>\n\n![[Loop]]\n",
        );
        assert!(!html.contains("title: x"));
        assert!(html.contains(
            "<a class=\"internal-link\" href=\"inkstead://open?path=Notes%2FCells.md&amp;anchor=Membrane\">the membrane</a>"
        ));
        assert!(html.contains(
            "<a class=\"internal-link unresolved\" href=\"inkstead://open?create=Missing\">Missing</a>"
        ));
        assert!(html.contains("href=\"inkstead://open?path=Notes%2FCells.md\">md</a>"));
        assert!(html.contains("<a class=\"tag\" href=\"inkstead://tag/bio/cell\">#bio/cell</a>"));
        assert!(html.contains("<code>#notag</code>"));
        assert!(html.contains(
            "<img class=\"embed-image\" src=\"file:///lib/img/photo.png\" alt=\"photo.png\" width=\"300\" height=\"200\" />"
        ));
        assert!(html.contains("<div class=\"embed-note\" data-path=\"Notes/Cells.md\">"));
        assert!(html.contains("Thin"));
        assert!(!html.contains("Dense"));
        assert!(!html.contains("<script>"));
        assert!(html.contains("&lt;script&gt;"));
        assert!(html.contains("embed-cycle"));
    }

    #[test]
    fn block_ids_are_hidden() {
        let html = ctx_render(
            "> Source: [[Cells|text, p. 1]] ^kxapw03ekd0\n\nA paragraph ^h8w8035cd4a\n\n> [!quote|yellow] [[Cells|p. 12]]\n> The cell.\n\n^h01jbx4q8r\n\nLine one\n^abc-1\n\n- item ^li1\n\nNot an id: x^y, 2^10, ^ alone, a ^b_c and `code ^id`\n",
        );
        for id in ["kxapw03ekd0", "h8w8035cd4a", "h01jbx4q8r", "abc-1", "li1"] {
            assert!(
                !html.contains(&format!("^{id}<")) && !html.contains(&format!(" ^{id}")),
                "{id} shown: {html}"
            );
            assert!(
                html.contains(&format!("<a class=\"block-id\" id=\"^{id}\"></a>")),
                "{id}: {html}"
            );
        }
        assert!(
            html.contains(">text, p. 1</a><a class=\"block-id\""),
            "{html}"
        );
        assert!(
            html.contains("<p>A paragraph<a class=\"block-id\" id=\"^h8w8035cd4a\"></a></p>"),
            "{html}"
        );
        assert!(!html.contains("<p><a class=\"block-id\""), "{html}");
        assert!(
            html.contains("<p>Line one<a class=\"block-id\" id=\"^abc-1\"></a></p>"),
            "{html}"
        );
        assert!(
            html.contains("Not an id: x^y, 2^10, ^ alone, a ^b_c and <code>code ^id</code>"),
            "{html}"
        );
    }

    #[test]
    fn sections() {
        let text = "# A\nx\n## B *b*\ny\n### C\nz\n## D\nw\n";
        assert_eq!(
            section(text, "b b").as_deref(),
            Some("## B *b*\ny\n### C\nz\n")
        );
        assert_eq!(section(text, "nope"), None);
    }
}
