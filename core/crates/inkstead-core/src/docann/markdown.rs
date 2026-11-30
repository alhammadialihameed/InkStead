// SPDX-License-Identifier: GPL-3.0-or-later

//! The Markdown mirror of an annotation document (DOC-07): `File.pdf.md`
//! and `Book.epub.md`, format version 1 as described in
//! `docs/formats/annotation-format.md`.
//!
//! [`render`] writes the file from the annotation document; [`parse`]
//! reads back what a user may change outside Inkstead (front matter
//! properties, free text, section text and the notes under annotations)
//! and [`apply`] takes those changes into the document.

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet};

use serde_json::{Value, json};

use super::{AnnDoc, AnnKind, Annotation, Bookmark, Excerpt, nearest_color_name};
use crate::markdown::props::front_matter;
use crate::text::natural_cmp;
use crate::util::rfc3339_utc;

/// Format version written in `inkstead-format`.
pub const FORMAT_VERSION: u32 = 1;

const ANCHOR_START: &str = "<!-- inkstead:anchor ";
const ANCHOR_END: &str = " -->";

/// Front matter keys that the core writes. Every other key is the user's
/// and is kept as written.
const FIXED_KEYS: &[&str] = &[
    "inkstead-type",
    "inkstead-format",
    "source",
    "source-sha256",
    "source-pages",
    "position",
    "progress",
    "created",
    "modified",
];

/// Import metadata kept in the document's `meta` map and written to the
/// front matter when present (DOC-11, DOC-12).
pub const IMPORT_KEYS: &[&str] = &[
    "source-url",
    "saved",
    "author",
    "published",
    "source-original",
    "conversion-method",
];

/// Words for the generated headings and links, per app language. Parsing
/// recognizes all of them.
struct Words {
    page: &'static str,
    page_short: &'static str,
    bookmarks: &'static str,
    excerpts: &'static str,
    not_found: &'static str,
    excerpt_from: &'static str,
    notes: &'static str,
}

const EN: Words = Words {
    page: "Page",
    page_short: "p.",
    bookmarks: "Bookmarks",
    excerpts: "Excerpts",
    not_found: "Not found",
    excerpt_from: "excerpt from",
    notes: "Notes",
};
const NL: Words = Words {
    page: "Pagina",
    page_short: "p.",
    bookmarks: "Bladwijzers",
    excerpts: "Fragmenten",
    not_found: "Niet gevonden",
    excerpt_from: "fragment van",
    notes: "Notities",
};
const AR: Words = Words {
    page: "الصفحة",
    page_short: "ص.",
    bookmarks: "الإشارات المرجعية",
    excerpts: "المقتطفات",
    not_found: "غير موجود",
    excerpt_from: "مقتطف من",
    notes: "الملاحظات",
};

fn words(lang: &str) -> &'static Words {
    match lang.split(['-', '_']).next().unwrap_or("") {
        "nl" => &NL,
        "ar" => &AR,
        _ => &EN,
    }
}

/// "Notes" and "Page", for the notes at the end of a PDF export (DOC-06).
#[cfg(feature = "pdfium")]
pub(crate) fn notes_words(lang: &str) -> (&'static str, &'static str) {
    let w = words(lang);
    (w.notes, w.page)
}

const ALL_WORDS: [&Words; 3] = [&EN, &NL, &AR];

/// Everything [`render`] needs besides the annotation document itself.
#[derive(Clone, Debug, Default)]
pub struct RenderContext {
    /// `pdf` or `epub`.
    pub kind: String,
    /// File name of the source document, as used in links (`Chapter3.pdf`).
    pub source_name: String,
    pub source_sha256: String,
    /// PDF page count.
    pub pages: Option<u32>,
    /// Chapters in reading order: (href, title). Used for EPUB sections.
    pub chapters: Vec<(String, String)>,
    /// Page index (from 0) to the item path of its ink preview, relative to
    /// the folder of the Markdown file (`File.pdf.ink/p-....svg`).
    pub ink_embeds: BTreeMap<u32, String>,
    /// Right-to-left document: order within a line runs right to left.
    pub rtl: bool,
    /// App language for headings (`en`, `nl`, `ar`).
    pub lang: String,
    /// The reading position and progress to write (only on close and at
    /// most every 5 minutes; `None` keeps what the file had).
    pub position: Option<String>,
    pub progress: Option<u32>,
    /// Write pages without annotations or ink too (setting off by default).
    pub include_empty_pages: bool,
}

/// One section of the file, in order.
#[derive(Clone, Debug, PartialEq, Eq, PartialOrd, Ord)]
enum SectionKey {
    Page(u32),
    Chapter(usize, String),
    NotFound,
}

impl SectionKey {
    /// The key under which section free text is stored (`page:12` with
    /// the page number from 1, `chapter:<href>`, `notfound`).
    fn store_key(&self) -> String {
        match self {
            SectionKey::Page(p) => format!("page:{}", p + 1),
            SectionKey::Chapter(_, href) => format!("chapter:{href}"),
            SectionKey::NotFound => "notfound".to_owned(),
        }
    }
}

/// Escapes a JSON text for an HTML comment: `--` must not appear inside.
fn comment_safe(json: &str) -> String {
    json.replace("--", "-\\u002d")
}

fn yaml_string(s: &str) -> String {
    serde_json::to_string(s).unwrap_or_else(|_| "\"\"".to_owned())
}

/// The anchor comment of an annotation.
fn anchor_line(a: &Annotation) -> String {
    let mut obj = serde_json::Map::new();
    obj.insert("id".into(), json!(a.id));
    obj.insert("kind".into(), json!(a.kind.as_str()));
    obj.insert("color".into(), json!(a.color));
    if let Some(page) = a.page {
        obj.insert("page".into(), json!(page + 1));
    }
    if !a.quads.is_empty() {
        let quads: Vec<Value> = a
            .quads
            .iter()
            .map(|q| Value::Array(q.iter().map(|v| json!(round2(*v))).collect()))
            .collect();
        obj.insert("quads".into(), Value::Array(quads));
    }
    if let Some(cfi) = &a.cfi {
        obj.insert("cfi".into(), json!(cfi));
    }
    if let Some(chapter) = &a.chapter {
        obj.insert("chapter".into(), json!(chapter));
    }
    if let Some(locator) = &a.locator {
        // A Readium Locator is JSON itself: kept as an object.
        let value = serde_json::from_str::<Value>(locator)
            .ok()
            .filter(Value::is_object)
            .unwrap_or_else(|| json!(locator));
        obj.insert("locator".into(), value);
    }
    if !a.before.is_empty() {
        obj.insert("before".into(), json!(a.before));
    }
    if !a.after.is_empty() {
        obj.insert("after".into(), json!(a.after));
    }
    obj.insert("created".into(), json!(rfc3339_utc(a.created_ms)));
    let text = serde_json::to_string(&Value::Object(obj)).unwrap_or_default();
    format!("{ANCHOR_START}{}{ANCHOR_END}", comment_safe(&text))
}

fn round2(v: f64) -> f64 {
    (v * 100.0).round() / 100.0
}

fn callout_type(kind: AnnKind) -> &'static str {
    match kind {
        AnnKind::Highlight | AnnKind::Underline => "quote",
        AnnKind::Strikethrough => "failure",
        AnnKind::Note => "note",
    }
}

/// The wiki link to the location of an annotation.
fn location_link(
    ctx: &RenderContext,
    w: &Words,
    page: Option<u32>,
    chapter_title: Option<&str>,
) -> String {
    match page {
        Some(p) => format!(
            "[[{}#page={}|{} {}]]",
            ctx.source_name,
            p + 1,
            w.page_short,
            p + 1
        ),
        None => match chapter_title {
            Some(t) if !t.is_empty() => format!("[[{}|{}]]", ctx.source_name, link_label(t)),
            _ => format!("[[{}]]", ctx.source_name),
        },
    }
}

/// A link label cannot hold `|`, `]` or line breaks.
fn link_label(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            '|' | '[' | ']' | '\n' | '\r' => ' ',
            c => c,
        })
        .collect::<String>()
        .trim()
        .to_owned()
}

fn section_of(ctx: &RenderContext, a: &Annotation) -> SectionKey {
    if let Some(page) = a.page {
        if ctx.pages.is_none_or(|n| page < n) {
            return SectionKey::Page(page);
        }
        return SectionKey::NotFound;
    }
    if let Some(chapter) = &a.chapter
        && let Some(i) = ctx.chapters.iter().position(|(href, _)| href == chapter)
    {
        return SectionKey::Chapter(i, chapter.clone());
    }
    SectionKey::NotFound
}

fn order_in_section(ctx: &RenderContext, a: &Annotation, b: &Annotation) -> Ordering {
    if a.page.is_some() {
        let (ta, tb) = (a.top(), b.top());
        if (ta - tb).abs() > 2.0 {
            return ta.partial_cmp(&tb).unwrap_or(Ordering::Equal);
        }
        let by_x = a.left().partial_cmp(&b.left()).unwrap_or(Ordering::Equal);
        let by_x = if ctx.rtl { by_x.reverse() } else { by_x };
        return by_x.then(a.created_ms.cmp(&b.created_ms));
    }
    let progression = |x: &Annotation| {
        x.locator
            .as_deref()
            .and_then(super::locator_info)
            .and_then(|i| i.progression)
    };
    if let (Some(pa), Some(pb)) = (progression(a), progression(b)) {
        return pa.total_cmp(&pb).then(a.created_ms.cmp(&b.created_ms));
    }
    let la = a.cfi.as_deref().unwrap_or("");
    let lb = b.cfi.as_deref().unwrap_or("");
    natural_cmp(la, lb).then(a.created_ms.cmp(&b.created_ms))
}

fn chapter_title(ctx: &RenderContext, href: &str) -> String {
    ctx.chapters
        .iter()
        .find(|(h, _)| h == href)
        .map(|(_, t)| t.clone())
        .unwrap_or_default()
}

fn heading(ctx: &RenderContext, w: &Words, key: &SectionKey) -> String {
    match key {
        SectionKey::Page(p) => format!("## {} {}", w.page, p + 1),
        SectionKey::Chapter(i, href) => {
            let title = chapter_title(ctx, href);
            let title = title.replace('\n', " ");
            if title.trim().is_empty() {
                format!("## {} {}", w.page, i + 1)
            } else {
                format!("## {}", title.trim())
            }
        }
        SectionKey::NotFound => format!("## {}", w.not_found),
    }
}

/// Writes the Markdown file for `doc`. With `clean`, writes the shareable
/// copy for "Export annotations" instead: no front matter, anchors or
/// block ids.
pub fn render(doc: &AnnDoc, ctx: &RenderContext, clean: bool) -> String {
    let w = words(&ctx.lang);
    let mut out = String::new();
    if !clean {
        render_front_matter(doc, ctx, &mut out);
    }
    let free = doc.free_text();
    if free.trim().is_empty() {
        out.push_str(&format!("# {}\n", ctx.source_name));
    } else {
        out.push_str(free.trim_end_matches('\n'));
        out.push('\n');
    }

    let mut bookmarks = doc.bookmarks();
    bookmarks.sort_by(|a, b| {
        a.page
            .cmp(&b.page)
            .then_with(|| {
                natural_cmp(
                    a.href.as_deref().unwrap_or(""),
                    b.href.as_deref().unwrap_or(""),
                )
            })
            .then(a.created_ms.cmp(&b.created_ms))
    });
    if !bookmarks.is_empty() {
        out.push_str(&format!("\n## {}\n\n", w.bookmarks));
        for b in &bookmarks {
            out.push_str(&bookmark_line(ctx, w, b));
        }
    }

    let mut sections: BTreeMap<SectionKey, Vec<Annotation>> = BTreeMap::new();
    for a in doc.annotations() {
        sections.entry(section_of(ctx, &a)).or_default().push(a);
    }
    let texts = doc.sections();
    if !clean {
        for key in texts.keys() {
            if let Some(k) = parse_store_key(ctx, key) {
                sections.entry(k).or_default();
            }
        }
        for page in ctx.ink_embeds.keys() {
            sections.entry(SectionKey::Page(*page)).or_default();
        }
    }
    if ctx.include_empty_pages
        && let Some(n) = ctx.pages
    {
        for p in 0..n {
            sections.entry(SectionKey::Page(p)).or_default();
        }
    }
    for (key, mut items) in sections {
        items.sort_by(|a, b| order_in_section(ctx, a, b));
        out.push('\n');
        out.push_str(&heading(ctx, w, &key));
        out.push_str("\n\n");
        if let SectionKey::Page(p) = key
            && let Some(embed) = ctx.ink_embeds.get(&p)
            && !clean
        {
            out.push_str(&format!("![[{embed}]]\n\n"));
        }
        if let Some(text) = texts.get(&key.store_key()).filter(|t| !t.trim().is_empty()) {
            out.push_str(text.trim_matches('\n'));
            out.push_str("\n\n");
        }
        for a in &items {
            render_unit(ctx, w, a, clean, &mut out);
        }
    }

    let excerpts = doc.excerpts();
    if !excerpts.is_empty() {
        out.push_str(&format!("\n## {}\n\n", w.excerpts));
        let mut excerpts = excerpts;
        excerpts.sort_by(|a, b| a.page.cmp(&b.page).then(a.created_ms.cmp(&b.created_ms)));
        for e in &excerpts {
            out.push_str(&excerpt_line(w, e, clean));
        }
    }
    while out.ends_with("\n\n") {
        out.pop();
    }
    out
}

fn render_front_matter(doc: &AnnDoc, ctx: &RenderContext, out: &mut String) {
    out.push_str("---\n");
    let kind = if ctx.kind == "epub" {
        "epub-annotations"
    } else {
        "pdf-annotations"
    };
    out.push_str(&format!("inkstead-type: {kind}\n"));
    out.push_str(&format!("inkstead-format: {FORMAT_VERSION}\n"));
    out.push_str(&format!(
        "source: {}\n",
        yaml_string(&format!("[[{}]]", ctx.source_name))
    ));
    if !ctx.source_sha256.is_empty() {
        out.push_str(&format!("source-sha256: {}\n", ctx.source_sha256));
    }
    if let Some(pages) = ctx.pages {
        out.push_str(&format!("source-pages: {pages}\n"));
    }
    let position = ctx.position.clone().or_else(|| doc.meta_str("md-position"));
    if let Some(p) = position.filter(|p| !p.is_empty()) {
        if p.chars().all(|c| c.is_ascii_digit()) {
            out.push_str(&format!("position: {p}\n"));
        } else {
            out.push_str(&format!("position: {}\n", yaml_string(&p)));
        }
    }
    let progress = ctx
        .progress
        .or_else(|| doc.meta_str("md-progress").and_then(|p| p.parse().ok()));
    if let Some(p) = progress {
        out.push_str(&format!("progress: {}\n", p.min(100)));
    }
    for key in IMPORT_KEYS {
        if let Some(v) = doc.meta_str(key).filter(|v| !v.is_empty()) {
            out.push_str(&format!("{key}: {}\n", yaml_string(&v)));
        }
    }
    out.push_str(&format!("created: {}\n", rfc3339_utc(doc.created())));
    out.push_str(&format!(
        "modified: {}\n",
        rfc3339_utc(doc.modified().max(doc.created()))
    ));
    if let Some(user) = doc.meta_str("frontmatter") {
        let user = user.trim_end_matches('\n');
        if !user.trim().is_empty() {
            out.push_str(user);
            out.push('\n');
        }
    }
    out.push_str("---\n\n");
}

fn bookmark_line(ctx: &RenderContext, w: &Words, b: &Bookmark) -> String {
    let link = match (b.page, &b.href) {
        (Some(_), _) => location_link(ctx, w, b.page, None),
        (None, Some(href)) => location_link(ctx, w, None, Some(&chapter_title(ctx, href))),
        (None, None) => location_link(ctx, w, None, None),
    };
    let title = b.title.replace('\n', " ");
    if title.trim().is_empty() {
        format!("- {link}\n")
    } else {
        format!("- {link} {}\n", title.trim())
    }
}

fn excerpt_line(w: &Words, e: &Excerpt, clean: bool) -> String {
    let target = e.target.strip_suffix(".md").unwrap_or(&e.target);
    let id = if clean {
        String::new()
    } else {
        format!(" ^{}", e.id)
    };
    format!(
        "- [[{target}]] ← {} {} {}{id}\n",
        w.excerpt_from,
        w.page_short,
        e.page + 1
    )
}

fn render_unit(ctx: &RenderContext, w: &Words, a: &Annotation, clean: bool, out: &mut String) {
    if !clean {
        out.push_str(&anchor_line(a));
        out.push('\n');
    }
    let title = a.chapter.as_deref().map(|h| chapter_title(ctx, h));
    let link = location_link(ctx, w, a.page, title.as_deref());
    out.push_str(&format!(
        "> [!{}|{}] {link}\n",
        callout_type(a.kind),
        nearest_color_name(&a.color)
    ));
    for line in a.text.lines() {
        let line = line.trim_end();
        if line.is_empty() {
            out.push_str(">\n");
        } else {
            out.push_str(&format!("> {line}\n"));
        }
    }
    out.push('\n');
    if !clean {
        out.push_str(&format!("^{}\n\n", a.id));
    }
    let note = a.note.trim_matches('\n');
    if !note.trim().is_empty() {
        out.push_str(note);
        out.push_str("\n\n");
    }
}

fn parse_store_key(ctx: &RenderContext, key: &str) -> Option<SectionKey> {
    if let Some(n) = key.strip_prefix("page:") {
        let n: u32 = n.parse().ok()?;
        return n.checked_sub(1).map(SectionKey::Page);
    }
    if let Some(href) = key.strip_prefix("chapter:") {
        let i = ctx.chapters.iter().position(|(h, _)| h == href)?;
        return Some(SectionKey::Chapter(i, href.to_owned()));
    }
    (key == "notfound").then_some(SectionKey::NotFound)
}

/// What [`parse`] found in a Markdown mirror.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Parsed {
    /// The file carries `inkstead-type` (it was written by Inkstead).
    pub ours: bool,
    /// The user's own front matter lines, as written.
    pub user_front_matter: String,
    /// Everything above the first level-2 heading.
    pub free_text: String,
    /// Annotation id to its note text.
    pub notes: BTreeMap<String, String>,
    /// Ids whose anchor is present, in file order.
    pub anchors: Vec<String>,
    /// Section store key to free text under the heading outside units.
    pub sections: BTreeMap<String, String>,
    /// `modified` from the front matter, in ms.
    pub modified_ms: Option<i64>,
    /// Lines with an anchor whose JSON could not be read (from 1).
    pub broken_anchors: Vec<usize>,
}

/// The id in an anchor line, when the line is one.
fn anchor_id(line: &str) -> Option<Result<String, ()>> {
    let body = line.trim().strip_prefix(ANCHOR_START.trim_end())?;
    let body = body.trim_start().strip_suffix("-->")?.trim();
    let value: Value = match serde_json::from_str(body) {
        Ok(v) => v,
        Err(_) => return Some(Err(())),
    };
    match value.get("id").and_then(Value::as_str) {
        Some(id) if !id.is_empty() => Some(Ok(id.to_owned())),
        _ => Some(Err(())),
    }
}

/// Recognizes a generated heading. Returns the store key for its section,
/// or `""` for the Bookmarks and Excerpts headings.
fn section_heading(chapters: &[(String, String)], title: &str) -> String {
    let title = title.trim();
    for w in ALL_WORDS {
        if let Some(rest) = title.strip_prefix(w.page)
            && let Ok(n) = rest.trim().parse::<u32>()
        {
            return format!("page:{n}");
        }
        if title == w.bookmarks || title == w.excerpts {
            return String::new();
        }
        if title == w.not_found {
            return "notfound".to_owned();
        }
    }
    if let Some((href, _)) = chapters.iter().find(|(_, t)| t.trim() == title) {
        return format!("chapter:{href}");
    }
    format!("heading:{title}")
}

fn is_embed_line(line: &str) -> bool {
    let t = line.trim();
    t.starts_with("![[") && t.ends_with("]]") && t.contains(".ink/")
}

fn trim_block(lines: &[&str]) -> String {
    let start = lines.iter().position(|l| !l.trim().is_empty());
    let end = lines.iter().rposition(|l| !l.trim().is_empty());
    match (start, end) {
        (Some(s), Some(e)) => lines[s..=e].join("\n"),
        _ => String::new(),
    }
}

/// Reads a Markdown mirror. `chapters` maps EPUB chapter titles back to
/// their hrefs.
pub fn parse(text: &str, chapters: &[(String, String)]) -> Parsed {
    let mut parsed = Parsed::default();
    let body = match front_matter(text) {
        Some((yaml, whole)) => {
            read_front_matter(&text[yaml], &mut parsed);
            &text[whole.end..]
        }
        None => text,
    };
    let lines: Vec<&str> = body.split('\n').map(|l| l.trim_end_matches('\r')).collect();
    let first_h2 = lines
        .iter()
        .position(|l| l.starts_with("## "))
        .unwrap_or(lines.len());
    parsed.free_text = trim_block(&lines[..first_h2]);

    let mut i = first_h2;
    while i < lines.len() {
        let title = &lines[i][3..];
        let key = section_heading(chapters, title);
        let end = lines[i + 1..]
            .iter()
            .position(|l| l.starts_with("## "))
            .map_or(lines.len(), |p| i + 1 + p);
        if !key.is_empty() {
            parse_section(
                &lines[i + 1..end],
                i + 1,
                &key,
                &mut parsed,
                body_line_offset(text, body),
            );
        }
        i = end;
    }
    parsed
}

/// Line number (from 1) of the first body line in the whole text.
fn body_line_offset(text: &str, body: &str) -> usize {
    text[..text.len() - body.len()].matches('\n').count() + 1
}

fn parse_section(lines: &[&str], first: usize, key: &str, parsed: &mut Parsed, offset: usize) {
    // Split the section into units at anchor lines.
    let mut starts = Vec::new();
    for (n, line) in lines.iter().enumerate() {
        match anchor_id(line) {
            Some(Ok(id)) => starts.push((n, id)),
            Some(Err(())) => parsed.broken_anchors.push(offset + first + n),
            None => {}
        }
    }
    let head_end = starts.first().map_or(lines.len(), |(n, _)| *n);
    let head: Vec<&str> = lines[..head_end]
        .iter()
        .copied()
        .filter(|l| !is_embed_line(l))
        .collect();
    let head = trim_block(&head);
    if !head.is_empty() {
        parsed.sections.insert(key.to_owned(), head);
    }
    for (idx, (start, id)) in starts.iter().enumerate() {
        let end = starts.get(idx + 1).map_or(lines.len(), |(n, _)| *n);
        let unit = &lines[start + 1..end];
        // Skip the callout, then the block id line.
        let mut j = 0;
        while j < unit.len() && (unit[j].starts_with('>') || unit[j].trim().is_empty()) {
            j += 1;
        }
        if j < unit.len() && unit[j].trim() == format!("^{id}") {
            j += 1;
        }
        let note: Vec<&str> = unit[j..]
            .iter()
            .copied()
            .filter(|l| !is_embed_line(l))
            .collect();
        parsed.anchors.push(id.clone());
        parsed.notes.insert(id.clone(), trim_block(&note));
    }
}

/// Splits front matter into the fixed keys (read) and the user's own
/// entries (kept as written, including their indented continuation lines).
fn read_front_matter(yaml: &str, parsed: &mut Parsed) {
    let mut user = Vec::new();
    let mut fixed_entry = false;
    for line in yaml.lines() {
        let top = !line.starts_with([' ', '\t', '-']) && !line.trim().is_empty();
        if top {
            let key = line.split(':').next().unwrap_or("").trim();
            fixed_entry = FIXED_KEYS.contains(&key) || IMPORT_KEYS.contains(&key);
            if key == "inkstead-type" {
                parsed.ours = true;
            }
            if key == "modified" {
                let value = line
                    .split_once(':')
                    .map_or("", |(_, v)| v)
                    .trim()
                    .trim_matches('"');
                parsed.modified_ms = parse_rfc3339(value);
            }
        }
        if !fixed_entry {
            user.push(line);
        }
    }
    parsed.user_front_matter = user.join("\n").trim_matches('\n').to_owned();
}

/// Parses `YYYY-MM-DDTHH:MM:SSZ` (what [`rfc3339_utc`] writes).
fn parse_rfc3339(s: &str) -> Option<i64> {
    let b = s.as_bytes();
    if b.len() < 20 || b[4] != b'-' || b[10] != b'T' {
        return None;
    }
    let n = |r: std::ops::Range<usize>| s.get(r)?.parse::<i64>().ok();
    let (y, mo, d) = (n(0..4)?, n(5..7)?, n(8..10)?);
    let (h, mi, se) = (n(11..13)?, n(14..16)?, n(17..19)?);
    // Days from civil (Howard Hinnant).
    let y2 = if mo <= 2 { y - 1 } else { y };
    let era = y2.div_euclid(400);
    let yoe = y2 - era * 400;
    let mp = (mo + 9) % 12;
    let doy = (153 * mp + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    let days = era * 146_097 + doe - 719_468;
    Some(((days * 24 + h) * 60 + mi) * 60_000 + se * 1000)
}

/// What [`apply`] changed in the document.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Applied {
    pub notes_changed: Vec<String>,
    pub deleted: Vec<String>,
}

/// Whether a value read from the file is an edit to take in.
///
/// With a base (the file as the core last wrote or read it) this is a
/// three-way merge: the file must differ from the base, and the document
/// must still hold the base's value. When the document moved on since
/// (an edit in the app, an update from another device) the document wins:
/// a file written from an older state never undoes a newer one.
///
/// Without a base nothing is known about who changed what, so only
/// additions are taken: a value is filled in where the document has none.
fn take(file: &str, base: Option<&str>, current: &str) -> bool {
    let (file, current) = (file.trim(), current.trim());
    if file == current {
        return false;
    }
    match base.map(str::trim) {
        Some(base) => file != base && current == base,
        None => current.is_empty(),
    }
}

/// Takes a user's edits to the Markdown mirror into the annotation
/// document: notes, free text, section text and front matter properties,
/// as far as they changed since `base` (see [`take`]). `current` is the
/// document as it renders now, parsed. An annotation is deleted when its
/// unit was in `base` and was removed from the file, and its note was not
/// changed elsewhere since. Without a base nothing is deleted.
pub(crate) fn apply(
    doc: &AnnDoc,
    parsed: &Parsed,
    base: Option<&Parsed>,
    current: &Parsed,
    now: i64,
) -> Applied {
    let mut applied = Applied::default();
    if !parsed.ours {
        return applied;
    }
    let base = base.filter(|b| b.ours);
    if take(
        &parsed.user_front_matter,
        base.map(|b| b.user_front_matter.as_str()),
        &current.user_front_matter,
    ) {
        doc.set_meta_str(
            "frontmatter",
            (!parsed.user_front_matter.is_empty()).then_some(parsed.user_front_matter.as_str()),
        );
    }
    if take(
        &parsed.free_text,
        base.map(|b| b.free_text.as_str()),
        &current.free_text,
    ) {
        doc.set_free_text(&parsed.free_text);
    }
    let keys: BTreeSet<&String> = current
        .sections
        .keys()
        .chain(parsed.sections.keys())
        .chain(base.into_iter().flat_map(|b| b.sections.keys()))
        .collect();
    for key in keys {
        let old = current.sections.get(key).map_or("", String::as_str);
        let new = parsed.sections.get(key).map_or("", String::as_str);
        let was = base.map(|b| b.sections.get(key).map_or("", String::as_str));
        if take(new, was, old) {
            doc.set_section(key, new);
        }
    }
    let present: BTreeSet<&str> = parsed.anchors.iter().map(String::as_str).collect();
    for a in doc.annotations() {
        let was = base.and_then(|b| b.notes.get(&a.id)).map(String::as_str);
        let in_base = base.is_some_and(|b| b.anchors.contains(&a.id));
        let now_note = current.notes.get(&a.id).unwrap_or(&a.note);
        match parsed.notes.get(&a.id) {
            Some(note) => {
                // A unit that is not in the base was not written by this
                // device: nothing is known about its note, so only fill
                // one in.
                let was = if in_base { was } else { None };
                if take(note, was, now_note) {
                    doc.update_annotation(&a.id, None, Some(note), now);
                    applied.notes_changed.push(a.id.clone());
                }
            }
            None if in_base
                && !present.contains(a.id.as_str())
                && was.is_some_and(|w| w.trim() == now_note.trim()) =>
            {
                doc.delete_annotation(&a.id);
                applied.deleted.push(a.id.clone());
            }
            None => {}
        }
    }
    applied
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::docann::AnnDoc;

    fn sample(doc: &AnnDoc) {
        doc.init("pdf", 1_761_383_643_000);
        doc.insert_annotation(&Annotation {
            id: "a1b2c3".into(),
            kind: AnnKind::Highlight,
            color: "#FFD60080".into(),
            page: Some(11),
            quads: vec![[72.1, 540.2, 310.5, 540.2, 72.1, 552.0, 310.5, 552.0]],
            cfi: None,
            chapter: None,
            locator: None,
            text: "The cell is the smallest unit of life.".into(),
            before: "Research shows: ".into(),
            after: " This applies -- to".into(),
            note: "My note.".into(),
            created_ms: 1_761_386_515_000,
            modified_ms: 1_761_386_515_000,
        });
        doc.insert_annotation(&Annotation {
            id: "zz9".into(),
            kind: AnnKind::Underline,
            color: "#34C75980".into(),
            page: Some(11),
            quads: vec![[72.0, 100.0, 300.0, 100.0, 72.0, 112.0, 300.0, 112.0]],
            text: "Earlier on the page".into(),
            created_ms: 1_761_386_516_000,
            modified_ms: 1_761_386_516_000,
            ..Annotation::empty()
        });
        doc.set_bookmark(&Bookmark {
            id: "bm1".into(),
            page: Some(39),
            href: None,
            title: "Summary".into(),
            created_ms: 1,
        });
    }

    fn ctx() -> RenderContext {
        RenderContext {
            kind: "pdf".into(),
            source_name: "Chapter3.pdf".into(),
            source_sha256: "9f86".into(),
            pages: Some(412),
            lang: "en".into(),
            ..RenderContext::default()
        }
    }

    #[test]
    fn renders_the_documented_layout() {
        let doc = AnnDoc::detached("ann:test");
        sample(&doc);
        let md = render(&doc, &ctx(), false);
        assert!(md.starts_with("---\ninkstead-type: pdf-annotations\ninkstead-format: 1\n"));
        assert!(md.contains("source: \"[[Chapter3.pdf]]\"\n"));
        assert!(md.contains("source-pages: 412\n"));
        assert!(md.contains("\n# Chapter3.pdf\n"));
        assert!(md.contains("## Bookmarks\n\n- [[Chapter3.pdf#page=40|p. 40]] Summary\n"));
        assert!(md.contains("> [!quote|yellow] [[Chapter3.pdf#page=12|p. 12]]\n> The cell is the smallest unit of life.\n\n^a1b2c3\n\nMy note.\n"), "{md}");
        // Top to bottom on the page.
        assert!(md.find("^zz9").unwrap() < md.find("^a1b2c3").unwrap());
        // `--` cannot close the comment early.
        let anchor = md
            .lines()
            .find(|l| l.contains("a1b2c3") && l.starts_with("<!--"))
            .unwrap();
        assert_eq!(anchor.matches("--").count(), 2);
        let parsed = parse(&md, &[]);
        assert!(parsed.ours);
        assert_eq!(parsed.notes["a1b2c3"], "My note.");
        assert_eq!(parsed.notes["zz9"], "");
        assert!(parsed.broken_anchors.is_empty());

        let clean = render(&doc, &ctx(), true);
        assert!(!clean.contains("inkstead:anchor"));
        assert!(!clean.contains("^a1b2c3"));
    }

    #[test]
    fn round_trips_user_edits() {
        let doc = AnnDoc::detached("ann:test");
        sample(&doc);
        let md = render(&doc, &ctx(), false);
        let edited = md
            .replace(
                "My note.",
                "My note, changed in Obsidian.\n\nWith a second paragraph #tag.",
            )
            .replace("# Chapter3.pdf\n", "# Chapter3.pdf\n\nMy own intro.\n")
            .replace("---\n\n", "tags:\n  - biology\n---\n\n");
        let parsed = parse(&edited, &[]);
        assert_eq!(parsed.user_front_matter, "tags:\n  - biology");
        let base = parse(&md, &[]);
        let applied = apply(&doc, &parsed, Some(&base), &base, 5);
        assert_eq!(applied.notes_changed, vec!["a1b2c3".to_owned()]);
        let a = doc.annotation("a1b2c3").unwrap();
        assert_eq!(
            a.note,
            "My note, changed in Obsidian.\n\nWith a second paragraph #tag."
        );
        assert_eq!(doc.free_text(), "# Chapter3.pdf\n\nMy own intro.");
        let again = render(&doc, &ctx(), false);
        assert!(again.contains("tags:\n  - biology\n---"));
        assert!(again.contains("My own intro."));
        assert_eq!(parse(&again, &[]).notes, parsed.notes);

        // Deleting a whole unit deletes the annotation.
        let start = again.find("<!-- inkstead:anchor {\"id\":\"zz9\"").unwrap();
        let end = again[start..].find("^zz9\n").unwrap() + start + 5;
        let removed = format!("{}{}", &again[..start], &again[end..]);
        let base = parse(&again, &[]);
        let applied = apply(&doc, &parse(&removed, &[]), Some(&base), &base, 6);
        assert_eq!(applied.deleted, vec!["zz9".to_owned()]);
        assert!(doc.annotation("zz9").is_none());
    }

    #[test]
    fn keeps_section_text_and_reads_arabic_headings() {
        let doc = AnnDoc::detached("ann:test");
        sample(&doc);
        let mut c = ctx();
        c.lang = "ar".into();
        let md = render(&doc, &c, false);
        assert!(md.contains("## الصفحة 12\n"));
        let edited = md.replace("## الصفحة 12\n\n", "## الصفحة 12\n\nملاحظة حرة\n\n");
        let parsed = parse(&edited, &[]);
        assert_eq!(
            parsed.sections.get("page:12").map(String::as_str),
            Some("ملاحظة حرة")
        );
        let base = parse(&md, &[]);
        apply(&doc, &parsed, Some(&base), &base, 7);
        assert!(render(&doc, &ctx(), false).contains("## Page 12\n\nملاحظة حرة\n"));
    }

    #[test]
    fn broken_anchor_is_reported() {
        let text = "---\ninkstead-type: pdf-annotations\n---\n\n# X\n\n## Page 1\n\n<!-- inkstead:anchor {broken -->\n> [!quote|yellow] x\n";
        let parsed = parse(text, &[]);
        assert_eq!(parsed.broken_anchors, vec![9]);
        assert!(parsed.anchors.is_empty());
    }

    #[test]
    fn reads_rfc3339() {
        assert_eq!(parse_rfc3339("1970-01-01T00:00:00Z"), Some(0));
        assert_eq!(
            parse_rfc3339(&rfc3339_utc(1_761_386_515_000)),
            Some(1_761_386_515_000)
        );
    }
}
