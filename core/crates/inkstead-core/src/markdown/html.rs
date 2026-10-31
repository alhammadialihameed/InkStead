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
//! - Images in the library, `![](photo.png)` or `![[photo.png]]`, become
//!   `img.embed-image` with a `file://` URL; `![[photo.png|300]]` sets the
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
    to_html_with(text, note_path, ctx, &Rich::default())
}

/// [`to_html`] with the render cache, KaTeX macros, theme and custom
/// callout types (M6).
pub fn to_html_with(text: &str, note_path: &str, ctx: &HtmlContext<'_>, rich: &Rich<'_>) -> String {
    let mut out = render(text, note_path, ctx, &mut vec![note_path.to_owned()], rich);
    if rich.used_code_css.get() {
        out.push_str("<style class=\"code-theme\">");
        out.push_str(&super::highlight::code_css());
        out.push_str("</style>\n");
    }
    out
}

/// What rich blocks need from the library (M6). The default renders every
/// formula and diagram as source, waiting for the render service.
/// Reads the render cache by key.
pub type CacheReader<'a> = &'a dyn Fn(&str) -> Option<String>;

#[derive(Default)]
pub struct Rich<'a> {
    /// Reads the render cache by key.
    pub cached: Option<CacheReader<'a>>,
    /// The library's KaTeX macros as JSON, part of the math keys.
    pub macros: String,
    /// `light`, `dark` or `contrast`, part of the Mermaid keys.
    pub theme: String,
    pub callouts: Vec<super::callouts::CalloutType>,
    used_code_css: std::cell::Cell<bool>,
}

impl<'a> Rich<'a> {
    /// What a library passes: its cache reader, macros, theme and custom
    /// callouts.
    pub fn new(
        cached: Option<CacheReader<'a>>,
        macros: String,
        theme: String,
        callouts: Vec<super::callouts::CalloutType>,
    ) -> Self {
        Rich {
            cached,
            macros,
            theme,
            callouts,
            used_code_css: std::cell::Cell::new(false),
        }
    }

    fn theme(&self) -> &str {
        if self.theme.is_empty() {
            "light"
        } else {
            &self.theme
        }
    }

    fn get(&self, key: &str) -> Option<String> {
        self.cached.and_then(|f| f(key))
    }
}

/// `<span class="math">` for a formula: the cached KaTeX output, or the
/// source until the render service fills the cache. `data-key` is the
/// cache key, `data-tex` the source.
fn math_html(tex: &str, display: bool, rich: &Rich<'_>) -> String {
    use crate::render::{RenderKind, render_key};
    let kind = if display {
        RenderKind::DisplayMath
    } else {
        RenderKind::InlineMath
    };
    let key = render_key(kind, tex, &rich.macros, "");
    let class = if display {
        "math math-display"
    } else {
        "math math-inline"
    };
    match rich.get(&key) {
        Some(done) => format!(
            "<span class=\"{class} rendered\" data-key=\"{key}\" data-tex=\"{}\" dir=\"ltr\">{done}</span>",
            escape(tex)
        ),
        None => format!(
            "<span class=\"{class}\" data-key=\"{key}\" data-tex=\"{}\" dir=\"ltr\">{}</span>",
            escape(tex),
            escape(tex)
        ),
    }
}

/// A Mermaid diagram: the cached SVG, or the source.
fn mermaid_html(source: &str, rich: &Rich<'_>) -> String {
    use crate::render::{RenderKind, render_key};
    let theme = rich.theme();
    let key = render_key(RenderKind::Mermaid, source, "", theme);
    match rich.get(&key) {
        Some(svg) => format!(
            "<div class=\"mermaid rendered\" data-key=\"{key}\" data-theme=\"{}\" dir=\"ltr\">{svg}</div>\n",
            escape(theme)
        ),
        None => format!(
            "<div class=\"mermaid\" data-key=\"{key}\" data-theme=\"{}\" dir=\"ltr\"><pre class=\"mermaid-source\">{}</pre></div>\n",
            escape(theme),
            escape(source)
        ),
    }
}

/// The HTML of a fenced code block by its language.
fn code_block_html(
    info: &str,
    literal: &str,
    note_path: &str,
    base_index: &mut usize,
    rich: &Rich<'_>,
) -> String {
    use super::blocks::{MdBlockKind, fence_kind, info_lang};
    let lang = info_lang(info);
    match fence_kind(lang) {
        MdBlockKind::Math => format!(
            "<p class=\"math-block\">{}</p>\n",
            math_html(literal, true, rich)
        ),
        MdBlockKind::Mermaid => mermaid_html(literal, rich),
        MdBlockKind::Base => {
            let source = format!("{note_path}#{}", *base_index);
            *base_index += 1;
            format!(
                "<div class=\"base-view\" data-source=\"{}\"><pre class=\"base-source\">{}</pre></div>\n",
                escape(&source),
                escape(literal)
            )
        }
        MdBlockKind::Dataview => format!(
            "<div class=\"dataview\" data-hint=\"dataview\"><pre class=\"code\" dir=\"ltr\"><code>{}</code></pre></div>\n",
            escape(literal)
        ),
        _ => {
            let (html, highlighted) = super::highlight::code_html(lang, literal);
            if highlighted {
                rich.used_code_css.set(true);
            }
            html
        }
    }
}

/// Renders a node and what is below it with comrak.
fn node_html<'a>(node: &'a AstNode<'a>) -> String {
    let mut out = String::new();
    let _ = comrak::format_html(node, &options(), &mut out);
    out
}

/// A callout as HTML: `<details>` when it folds (open with `+`), a `<div>`
/// otherwise. The type is the canonical one (`summary` gives `abstract`);
/// `data-icon` and `--callout-color` come from the type or the metadata.
fn callout_html<'a>(
    node: &'a AstNode<'a>,
    nc: &comrak::nodes::NodeCallout,
    written: &str,
    rich: &Rich<'_>,
) -> String {
    use comrak::nodes::CalloutFold;
    let resolved = super::callouts::resolve(written, nc.metadata.as_deref(), &rich.callouts);
    let mut title = String::new();
    let mut content = String::new();
    for (i, child) in node.children().enumerate() {
        if i == 0 && matches!(child.data().value, NodeValue::CalloutTitle) {
            for part in child.children() {
                title.push_str(&node_html(part));
            }
            let t = title.trim();
            let t = t
                .strip_prefix("<p>")
                .and_then(|x| x.strip_suffix("</p>"))
                .unwrap_or(t);
            title = t.trim().to_owned();
        } else {
            content.push_str(&node_html(child));
        }
    }
    if title.is_empty() {
        title = escape(&resolved.default_title);
    }
    let fold = match nc.fold {
        CalloutFold::None => "none",
        CalloutFold::Expanded => "expanded",
        CalloutFold::Collapsed => "collapsed",
    };
    let mut attrs = format!(
        "class=\"callout\" data-callout=\"{}\" data-callout-fold=\"{fold}\" data-icon=\"{}\" style=\"--callout-color: {}\"",
        escape(if resolved.known {
            &resolved.name
        } else {
            "note"
        }),
        escape(&resolved.icon),
        escape(&resolved.color)
    );
    if !resolved.known {
        attrs.push_str(&format!(
            " data-callout-type=\"{}\"",
            escape(&resolved.name)
        ));
    }
    if let Some(meta) = &nc.metadata {
        attrs.push_str(&format!(" data-callout-metadata=\"{}\"", escape(meta)));
    }
    let title_html = format!(
        "<span class=\"callout-icon\" aria-hidden=\"true\"></span><span class=\"callout-title-inner\">{title}</span>"
    );
    match nc.fold {
        CalloutFold::None => format!(
            "<div {attrs}><div class=\"callout-title\">{title_html}</div><div class=\"callout-content\">\n{content}</div></div>\n"
        ),
        CalloutFold::Expanded => format!(
            "<details {attrs} open><summary class=\"callout-title\">{title_html}</summary><div class=\"callout-content\">\n{content}</div></details>\n"
        ),
        CalloutFold::Collapsed => format!(
            "<details {attrs}><summary class=\"callout-title\">{title_html}</summary><div class=\"callout-content\">\n{content}</div></details>\n"
        ),
    }
}

/// The note with Pandoc divs (MD-17): columns become `div.columns` with
/// `div.column` children and their widths, other divs keep their classes.
/// Text between divs is rendered as usual.
fn render_divs(
    text: &str,
    divs: &[super::divs::Div],
    note_path: &str,
    ctx: &HtmlContext<'_>,
    stack: &mut Vec<String>,
    rich: &Rich<'_>,
) -> String {
    let mut out = String::new();
    let mut pos = 0;
    for div in divs {
        if div.range.start > pos {
            out.push_str(&render_plain(
                &text[pos..div.range.start],
                note_path,
                ctx,
                stack,
                rich,
            ));
        }
        let mut attrs = String::new();
        if !div.id.is_empty() {
            attrs.push_str(&format!(" id=\"{}\"", escape(&div.id)));
        }
        attrs.push_str(&format!(" class=\"{}\"", escape(&div.classes.join(" "))));
        for (k, v) in &div.attrs {
            if k == "width"
                || k == "style"
                || !k.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')
            {
                continue;
            }
            attrs.push_str(&format!(
                " data-{}=\"{}\"",
                escape(k.trim_start_matches("data-")),
                escape(v)
            ));
        }
        if let Some(w) = div.attr("width").and_then(super::divs::parse_width) {
            attrs.push_str(&format!(" style=\"width:{}%;\"", fmt_percent(w)));
        }
        out.push_str(&format!("<div{attrs}>\n"));
        if div.is_columns() {
            let widths = div.column_widths();
            let mut inner = div.content.start;
            for (col, w) in div.columns().iter().zip(widths) {
                if col.range.start > inner {
                    let between = &text[inner..col.range.start];
                    if !between.trim().is_empty() {
                        out.push_str(&render_plain(between, note_path, ctx, stack, rich));
                    }
                }
                out.push_str(&format!(
                    "<div class=\"column\" style=\"width:{}%;\">\n",
                    fmt_percent(w)
                ));
                let body = &text[col.content.clone()];
                out.push_str(&render(body, note_path, ctx, stack, rich));
                out.push_str("</div>\n");
                inner = col.range.end;
            }
            if div.content.end > inner {
                let rest = &text[inner..div.content.end];
                if !rest.trim().is_empty() {
                    out.push_str(&render_plain(rest, note_path, ctx, stack, rich));
                }
            }
        } else {
            out.push_str(&render(
                &text[div.content.clone()],
                note_path,
                ctx,
                stack,
                rich,
            ));
        }
        out.push_str("</div>\n");
        pos = div.range.end;
    }
    if pos < text.len() {
        out.push_str(&render_plain(&text[pos..], note_path, ctx, stack, rich));
    }
    out
}

/// `0.4` as `40`, `1/3` as `33.33`.
fn fmt_percent(w: f32) -> String {
    let p = (w * 10000.0).round() / 100.0;
    let s = format!("{p:.2}");
    s.trim_end_matches('0').trim_end_matches('.').to_owned()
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

fn render(
    text: &str,
    note_path: &str,
    ctx: &HtmlContext<'_>,
    stack: &mut Vec<String>,
    rich: &Rich<'_>,
) -> String {
    let divs = super::divs::parse(text);
    if divs.is_empty() {
        render_plain(text, note_path, ctx, stack, rich)
    } else {
        render_divs(text, &divs, note_path, ctx, stack, rich)
    }
}

fn render_plain(
    text: &str,
    note_path: &str,
    ctx: &HtmlContext<'_>,
    stack: &mut Vec<String>,
    rich: &Rich<'_>,
) -> String {
    let arena = Arena::new();
    let root = parse(&arena, text);
    hide_block_ids(&arena, root);
    let mut base_index = 0usize;
    let nodes: Vec<_> = root.descendants().collect();
    for node in nodes {
        let value = node.data().value.clone();
        match value {
            NodeValue::FrontMatter(_) => node.detach(),
            NodeValue::WikiLink(w) => {
                let label = text_of(node);
                let html = wikilink_html(&w.url, w.embed, &label, note_path, ctx, stack, rich);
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
            NodeValue::Image(l) => {
                if l.url.is_empty() || has_scheme(&l.url) {
                    continue;
                }
                let path = percent_decode(&l.url);
                let found = resolve_relative(paths::parent(note_path), &path)
                    .filter(|p| ctx.resolver.contains(p))
                    .or_else(|| ctx.resolver.resolve(&path, note_path));
                if let Some(found) = found {
                    // Raw HTML, as for `![[...]]`: safe rendering blanks `file://` sources.
                    let alt = text_of(node);
                    let alt = if alt.is_empty() {
                        paths::name(&found).to_owned()
                    } else {
                        alt
                    };
                    let html = format!(
                        "<img class=\"embed-image\" src=\"{}\" alt=\"{}\" />",
                        escape(&file_url(ctx.root, &found)),
                        escape(&alt)
                    );
                    for child in node.children().collect::<Vec<_>>() {
                        child.detach();
                    }
                    node.data_mut().value = NodeValue::Raw(html);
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
            NodeValue::Math(m) => {
                node.data_mut().value = NodeValue::Raw(math_html(&m.literal, m.display_math, rich));
            }
            NodeValue::CodeBlock(cb) if cb.fenced => {
                let html = code_block_html(&cb.info, &cb.literal, note_path, &mut base_index, rich);
                node.data_mut().value = NodeValue::Raw(html);
            }
            _ => {}
        }
    }
    // Callouts last, inner ones first, so their content is final.
    let lines = super::Lines::new(text);
    let callouts: Vec<_> = root
        .descendants()
        .filter(|n| matches!(n.data().value, NodeValue::Callout(_)))
        .collect();
    for node in callouts.into_iter().rev() {
        let NodeValue::Callout(nc) = node.data().value.clone() else {
            continue;
        };
        let first = lines.line_text(lines.line_of(lines.range(node.data().sourcepos).start));
        let after = first.trim_start_matches(['>', ' ']);
        let written =
            super::callouts::parse_header(after).map_or_else(|| nc.callout_type.clone(), |h| h.0);
        let html = callout_html(node, &nc, &written, rich);
        for child in node.children().collect::<Vec<_>>() {
            child.detach();
        }
        node.data_mut().value = NodeValue::Raw(html);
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
    rich: &Rich<'_>,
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
    let inner = render(&body, &path, ctx, stack, rich);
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
    fn markdown_images() {
        let html = ctx_render(
            "![a photo](../img/photo.png) ![](photo.png) ![x](https://e.com/a.png) ![y](nope.png)\n",
        );
        assert!(
            html.contains(
                "<img class=\"embed-image\" src=\"file:///lib/img/photo.png\" alt=\"a photo\" />"
            ),
            "{html}"
        );
        assert!(
            html.contains(
                "<img class=\"embed-image\" src=\"file:///lib/img/photo.png\" alt=\"photo.png\" />"
            ),
            "{html}"
        );
        assert!(html.contains("src=\"https://e.com/a.png\""), "{html}");
        assert!(!html.contains("src=\"\""), "{html}");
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
