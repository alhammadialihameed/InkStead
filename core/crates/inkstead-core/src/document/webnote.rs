// SPDX-License-Identifier: GPL-3.0-or-later

//! A web page as a Markdown note (DOC-16, Q-DOC-9): fetched once, its
//! readable part found by a readability pass in the core (so every
//! platform saves the same note), and written as an ordinary `.md` note
//! with the properties `source`, `site` and `saved`. Pictures go into the
//! folder's `_media/`. The apps only hand over the link.
//!
//! The readability pass scores the page's blocks like Mozilla's
//! Readability: paragraphs give points to their containers, class and id
//! names that look like comments, menus or ads take points away, links
//! count against a container, and the best container is the article.
//! Menus, ads, forms and comments are left out.
//!
//! Privacy: only the page the person chose is fetched, once, as an
//! anonymous visitor (no cookies, no login). Nothing about the page is
//! stored anywhere but in the note.

use std::collections::HashMap;

use crate::epub::html::{Node, decode_entities, walk};
use crate::error::{Error, Result};
use crate::exchange::html::{self as to_md, Resolve, Tag};
use crate::library::Library;
use crate::paths;

/// Synced setting: download pictures with "Save as note" (on).
pub const PICTURES_KEY: &str = "web.pictures";

/// Largest page read.
pub const MAX_PAGE: usize = 8 << 20;
/// Largest picture saved.
pub const MAX_PICTURE: usize = 15 << 20;
/// The most pictures one page saves, and the most bytes in all: a page
/// can't fill the disk.
pub const MAX_PICTURES: u32 = 60;
pub const MAX_PICTURE_BYTES: usize = 80 << 20;
/// The most redirects one fetch follows.
const MAX_REDIRECTS: usize = 5;

/// Whether `ip` is on the public internet: not this device, the local
/// network, link-local, carrier-grade NAT, a documentation range or a
/// multicast group.
pub fn is_public_ip(ip: std::net::IpAddr) -> bool {
    use std::net::IpAddr;
    match ip {
        IpAddr::V4(v4) => {
            let o = v4.octets();
            !(v4.is_loopback()
                || v4.is_private()
                || v4.is_link_local()
                || v4.is_unspecified()
                || v4.is_broadcast()
                || v4.is_documentation()
                || v4.is_multicast()
                || o[0] == 0
                || (o[0] == 100 && (o[1] & 0xc0) == 64)
                || (o[0] == 192 && o[1] == 0 && o[2] == 0)
                || (o[0] == 198 && (o[1] & 0xfe) == 18)
                || o[0] >= 240)
        }
        IpAddr::V6(v6) => {
            if let Some(v4) = v6.to_ipv4_mapped() {
                return is_public_ip(IpAddr::V4(v4));
            }
            let s = v6.segments();
            !(v6.is_loopback()
                || v6.is_unspecified()
                || v6.is_multicast()
                || (s[0] & 0xfe00) == 0xfc00
                || (s[0] & 0xffc0) == 0xfe80
                || (s[0] == 0x2001 && s[1] == 0x0db8))
        }
    }
}

/// A web address a note may fetch (DOC-16): `http` or `https`, to a name or
/// a public address, never a local name (`localhost`, `.local`, a name
/// without a dot) or an address on this device or the local network.
pub fn check_web_url(url: &str) -> Result<()> {
    let refuse = |why: &str| {
        Err(Error::InvalidArgument(format!(
            "not a public web address: {why}"
        )))
    };
    let Ok(parsed) = reqwest::Url::parse(url) else {
        return refuse("unreadable");
    };
    if !matches!(parsed.scheme(), "http" | "https") {
        return refuse("only http and https");
    }
    let Some(host) = parsed.host_str() else {
        return refuse("no host");
    };
    let host = host.trim_start_matches('[').trim_end_matches(']');
    if let Ok(ip) = host.parse::<std::net::IpAddr>() {
        return if is_public_ip(ip) {
            Ok(())
        } else {
            refuse("a local address")
        };
    }
    let name = host.trim_end_matches('.').to_lowercase();
    let local = name == "localhost"
        || !name.contains('.')
        || [".localhost", ".local", ".internal", ".home.arpa", ".lan"]
            .iter()
            .any(|s| name.ends_with(s));
    if local {
        refuse("a local name")
    } else {
        Ok(())
    }
}

/// Resolves names to public addresses only, so a name that points into
/// the local network (or turns into one between two lookups) can't be
/// reached, also after a redirect.
struct PublicOnly;

impl reqwest::dns::Resolve for PublicOnly {
    fn resolve(&self, name: reqwest::dns::Name) -> reqwest::dns::Resolving {
        let host = name.as_str().to_owned();
        Box::pin(async move {
            let found: Vec<std::net::SocketAddr> = tokio::net::lookup_host((host.as_str(), 0))
                .await?
                .filter(|a| is_public_ip(a.ip()))
                .collect();
            if found.is_empty() {
                return Err(format!("{host} is not on the public internet").into());
            }
            let addrs: reqwest::dns::Addrs = Box::new(found.into_iter());
            Ok(addrs)
        })
    }
}
/// Pages with less readable text than this have no readable part.
const MIN_TEXT: usize = 140;

/// A failed fetch: `network: …`, so the apps can keep the link and save
/// it when the device is online again.
pub fn net(e: impl std::fmt::Display) -> Error {
    Error::InvalidArgument(format!("network: {e}"))
}

/// What a fetch gave.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Fetched {
    pub bytes: Vec<u8>,
    /// `text/html; charset=utf-8`, or empty.
    pub content_type: String,
    /// After redirects.
    pub url: String,
}

/// Fetches pages and pictures. The apps use [`HttpFetcher`]; tests use
/// saved pages.
pub trait PageFetcher: Send + Sync {
    fn get(&self, url: &str, max: usize) -> Result<Fetched>;
}

/// The network, as an anonymous visitor: no cookies, 30 seconds.
pub struct HttpFetcher;

impl PageFetcher for HttpFetcher {
    fn get(&self, url: &str, max: usize) -> Result<Fetched> {
        check_web_url(url)?;
        let url = url.to_owned();
        crate::sync::runtime().block_on(async move {
            let client = reqwest::Client::builder()
                .user_agent("Mozilla/5.0 (compatible; Inkstead)")
                .timeout(std::time::Duration::from_secs(30))
                .dns_resolver(std::sync::Arc::new(PublicOnly))
                .redirect(reqwest::redirect::Policy::custom(|attempt| {
                    if attempt.previous().len() >= MAX_REDIRECTS {
                        attempt.error("too many redirects")
                    } else if check_web_url(attempt.url().as_str()).is_err() {
                        attempt.error("a redirect to a local address")
                    } else {
                        attempt.follow()
                    }
                }))
                .build()
                .map_err(|e| net(e.to_string()))?;
            let mut resp = client
                .get(&url)
                .send()
                .await
                .map_err(|e| net(e.to_string()))?;
            if !resp.status().is_success() {
                return Err(net(format!("HTTP {}", resp.status().as_u16())));
            }
            let final_url = resp.url().to_string();
            let content_type = resp
                .headers()
                .get(reqwest::header::CONTENT_TYPE)
                .and_then(|v| v.to_str().ok())
                .unwrap_or("")
                .to_owned();
            let mut bytes = Vec::new();
            while let Some(chunk) = resp.chunk().await.map_err(|e| net(e.to_string()))? {
                bytes.extend_from_slice(&chunk);
                if bytes.len() > max {
                    return Err(Error::InvalidArgument("the page is too large".into()));
                }
            }
            Ok(Fetched {
                bytes,
                content_type,
                url: final_url,
            })
        })
    }
}

/// The readable part of a page.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Article {
    pub title: String,
    pub author: Option<String>,
    pub published: Option<String>,
    /// `og:site_name`, else the host.
    pub site: String,
    /// The page is written right to left (`dir="rtl"` or an Arabic,
    /// Hebrew or Persian `lang`).
    pub rtl: bool,
    /// The HTML of the readable part, menus and ads cut out.
    pub html: String,
    /// Readable text, for checks.
    pub text: String,
    /// Looks like a page behind a login or paywall: only part of it was
    /// readable.
    pub partial: bool,
}

// A small tree of the page.

#[derive(Debug)]
struct El {
    name: String,
    raw: String,
    /// Byte span of the element in the page, tags included.
    start: usize,
    end: usize,
    parent: Option<usize>,
    children: Vec<usize>,
    /// Text directly inside, decoded, whitespace collapsed.
    text_len: usize,
    commas: usize,
    /// Text inside `<a>` below this element.
    link_len: usize,
    /// All text below this element.
    all_len: usize,
}

const VOID: &[&str] = &[
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source",
    "track", "wbr",
];

/// Never readable.
const DROP: &[&str] = &[
    "script", "style", "noscript", "nav", "header", "footer", "aside", "form", "iframe", "button",
    "select", "textarea", "template", "dialog", "svg", "canvas", "object", "menu",
];

fn offset(base: &str, part: &str) -> usize {
    (part.as_ptr() as usize).saturating_sub(base.as_ptr() as usize)
}

fn attr_of(raw: &str, name: &str) -> Option<String> {
    let t = crate::epub::html::Tag {
        name: String::new(),
        closing: false,
        self_closing: false,
        raw,
    };
    t.attr(name)
}

fn collapse(s: &str) -> String {
    s.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn build(html: &str) -> Vec<El> {
    let mut els: Vec<El> = vec![El {
        name: "#root".into(),
        raw: String::new(),
        start: 0,
        end: html.len(),
        parent: None,
        children: Vec::new(),
        text_len: 0,
        commas: 0,
        link_len: 0,
        all_len: 0,
    }];
    let mut stack: Vec<usize> = vec![0];
    let mut raw_text_until: Option<String> = None;
    walk(html, |node| match node {
        Node::Tag(tag) => {
            let at = offset(html, tag.raw).saturating_sub(1);
            if let Some(until) = &raw_text_until {
                if !(tag.closing && &tag.name == until) {
                    return;
                }
                raw_text_until = None;
            }
            if tag.closing {
                if let Some(pos) = stack.iter().rposition(|&i| els[i].name == tag.name) {
                    let end = offset(html, tag.raw) + tag.raw.len() + 1;
                    for &i in &stack[pos..] {
                        els[i].end = end.min(html.len());
                    }
                    stack.truncate(pos.max(1));
                }
                return;
            }
            let parent = *stack.last().unwrap_or(&0);
            let idx = els.len();
            let end = offset(html, tag.raw) + tag.raw.len() + 1;
            els.push(El {
                name: tag.name.clone(),
                raw: tag.raw.to_owned(),
                start: at,
                end: end.min(html.len()),
                parent: Some(parent),
                children: Vec::new(),
                text_len: 0,
                commas: 0,
                link_len: 0,
                all_len: 0,
            });
            els[parent].children.push(idx);
            let void = tag.self_closing || VOID.contains(&tag.name.as_str());
            if !void {
                stack.push(idx);
                if matches!(tag.name.as_str(), "script" | "style" | "textarea") {
                    raw_text_until = Some(tag.name.clone());
                }
            }
        }
        Node::Text(t) => {
            if raw_text_until.is_some() {
                return;
            }
            let text = collapse(&decode_entities(t));
            if text.is_empty() {
                return;
            }
            let n = text.chars().count();
            let commas = text.matches([',', '،']).count();
            let top = *stack.last().unwrap_or(&0);
            els[top].text_len += n;
            els[top].commas += commas;
            let in_link = stack.iter().any(|&i| els[i].name == "a");
            for &i in &stack {
                els[i].all_len += n;
                if in_link {
                    els[i].link_len += n;
                }
            }
        }
    });
    // Elements never closed end where their parent ends.
    for i in (1..els.len()).rev() {
        if let Some(p) = els[i].parent
            && els[i].end < els[i].start
        {
            els[i].end = els[p].end;
        }
    }
    els
}

const UNLIKELY: &[&str] = &[
    "comment",
    "sidebar",
    "footer",
    "masthead",
    "menu",
    "nav",
    "advert",
    "ad-",
    "ads",
    "promo",
    "share",
    "social",
    "related",
    "subscribe",
    "paywall",
    "regwall",
    "newsletter",
    "cookie",
    "banner",
    "popup",
    "modal",
    "breadcrumb",
    "pagination",
    "sponsor",
    "widget",
    "skip",
    "toolbar",
    "outbrain",
    "taboola",
];
const LIKELY: &[&str] = &[
    "article", "body", "content", "entry", "main", "page", "post", "text", "story", "blog",
];

fn names(raw: &str) -> String {
    let mut s = attr_of(raw, "class").unwrap_or_default();
    s.push(' ');
    s.push_str(&attr_of(raw, "id").unwrap_or_default());
    if let Some(role) = attr_of(raw, "role") {
        s.push(' ');
        s.push_str(&role);
    }
    s.to_lowercase()
}

fn has_word(names: &str, words: &[&str]) -> bool {
    words.iter().any(|w| names.contains(w))
}

fn unlikely(el: &El) -> bool {
    if DROP.contains(&el.name.as_str()) {
        return true;
    }
    if matches!(el.name.as_str(), "body" | "html" | "article" | "main") {
        return false;
    }
    let n = names(&el.raw);
    let hidden = attr_of(&el.raw, "hidden").is_some()
        || attr_of(&el.raw, "aria-hidden").as_deref() == Some("true")
        || attr_of(&el.raw, "style").is_some_and(|s| s.replace(' ', "").contains("display:none"));
    hidden || (has_word(&n, UNLIKELY) && !has_word(&n, LIKELY))
}

fn class_weight(raw: &str) -> f64 {
    let n = names(raw);
    let mut w = 0.0;
    if has_word(&n, UNLIKELY) {
        w -= 25.0;
    }
    if has_word(&n, LIKELY) {
        w += 25.0;
    }
    w
}

fn removed(els: &[El]) -> Vec<bool> {
    let mut out = vec![false; els.len()];
    for i in 1..els.len() {
        let parent_removed = els[i].parent.is_some_and(|p| out[p]);
        out[i] = parent_removed || unlikely(&els[i]);
    }
    out
}

/// Scores the containers and returns the best one.
fn best(els: &[El], gone: &[bool]) -> Option<usize> {
    let mut score: HashMap<usize, f64> = HashMap::new();
    for (i, el) in els.iter().enumerate() {
        if gone[i]
            || !matches!(
                el.name.as_str(),
                "p" | "pre" | "td" | "blockquote" | "li" | "dd"
            )
        {
            continue;
        }
        let len = el.all_len;
        if len < 25 {
            continue;
        }
        let points = 1.0 + el.commas as f64 + (len as f64 / 100.0).min(3.0);
        let mut up = el.parent;
        let mut factor = 1.0;
        for _ in 0..3 {
            let Some(p) = up else { break };
            if p == 0 {
                break;
            }
            let base = *score.entry(p).or_insert_with(|| {
                let tag = match els[p].name.as_str() {
                    "div" | "article" | "main" | "section" => 5.0,
                    "pre" | "td" | "blockquote" => 3.0,
                    "ol" | "ul" | "dl" | "form" | "li" => -3.0,
                    "h1" | "h2" | "h3" | "th" => -5.0,
                    _ => 0.0,
                };
                tag + class_weight(&els[p].raw) + if els[p].name == "article" { 10.0 } else { 0.0 }
            });
            score.insert(p, base + points * factor);
            factor = if factor == 1.0 { 0.5 } else { factor / 3.0 };
            up = els[p].parent;
        }
    }
    score
        .into_iter()
        .filter(|(i, _)| !gone[*i])
        .map(|(i, s)| {
            let el = &els[i];
            let density = if el.all_len == 0 {
                1.0
            } else {
                el.link_len as f64 / el.all_len as f64
            };
            (i, s * (1.0 - density))
        })
        .max_by(|a, b| a.1.total_cmp(&b.1).then(b.0.cmp(&a.0)))
        .map(|(i, _)| i)
}

/// The HTML of element `i` with the removed elements below it cut out.
fn cleaned(html: &str, els: &[El], gone: &[bool], i: usize) -> String {
    let el = &els[i];
    let mut cuts: Vec<(usize, usize)> = Vec::new();
    let mut stack: Vec<usize> = el.children.clone();
    while let Some(c) = stack.pop() {
        if gone[c] {
            cuts.push((els[c].start, els[c].end));
        } else {
            stack.extend(els[c].children.iter().copied());
        }
    }
    cuts.sort();
    let mut out = String::new();
    let mut at = el.start;
    for (s, e) in cuts {
        if s >= at && e <= el.end && html.is_char_boundary(s) && html.is_char_boundary(e) {
            out.push_str(&html[at..s]);
            at = e;
        }
    }
    if html.is_char_boundary(at) && html.is_char_boundary(el.end) && at <= el.end {
        out.push_str(&html[at..el.end]);
    }
    out
}

fn meta(els: &[El], keys: &[&str]) -> Option<String> {
    for key in keys {
        for el in els.iter().filter(|e| e.name == "meta") {
            let name = attr_of(&el.raw, "property")
                .or_else(|| attr_of(&el.raw, "name"))
                .or_else(|| attr_of(&el.raw, "itemprop"))
                .unwrap_or_default()
                .to_lowercase();
            if name == *key
                && let Some(v) = attr_of(&el.raw, "content")
                && !v.trim().is_empty()
            {
                return Some(collapse(&v));
            }
        }
    }
    None
}

fn text_of(html: &str, el: &El) -> String {
    if el.start >= el.end || !html.is_char_boundary(el.start) || !html.is_char_boundary(el.end) {
        return String::new();
    }
    collapse(&crate::epub::html::to_text(&html[el.start..el.end]))
}

/// The host of `url`, without `www.`.
pub fn host_of(url: &str) -> String {
    let rest = url.split_once("://").map_or(url, |(_, r)| r);
    let host = rest.split(['/', '?', '#']).next().unwrap_or("");
    let host = host.rsplit('@').next().unwrap_or(host);
    let host = host.split(':').next().unwrap_or(host);
    host.trim_start_matches("www.").to_lowercase()
}

/// `href` made absolute against `base`.
pub fn absolute(base: &str, href: &str) -> String {
    let href = href.trim();
    if href.contains("://") || href.starts_with("mailto:") || href.starts_with("data:") {
        return href.to_owned();
    }
    let (scheme, rest) = base.split_once("://").unwrap_or(("https", base));
    if let Some(r) = href.strip_prefix("//") {
        return format!("{scheme}://{r}");
    }
    let host_end = rest.find('/').unwrap_or(rest.len());
    let origin = format!("{scheme}://{}", &rest[..host_end]);
    if href.starts_with('/') {
        return format!("{origin}{href}");
    }
    if href.starts_with('#') || href.starts_with('?') {
        let page = base.split(['#']).next().unwrap_or(base);
        let page = if href.starts_with('?') {
            page.split('?').next().unwrap_or(page)
        } else {
            page
        };
        return format!("{page}{href}");
    }
    let path = &rest[host_end..];
    let path = path.split(['?', '#']).next().unwrap_or("");
    let dir = path.rfind('/').map_or("/", |i| &path[..=i]);
    let mut parts: Vec<&str> = dir.split('/').filter(|p| !p.is_empty()).collect();
    for seg in href.split('/') {
        match seg {
            "." | "" => {}
            ".." => {
                parts.pop();
            }
            s => parts.push(s),
        }
    }
    let trailing = if href.ends_with('/') { "/" } else { "" };
    format!("{origin}/{}{trailing}", parts.join("/"))
}

const PAYWALL: &[&str] = &[
    "paywall",
    "subscribe to continue",
    "subscribe to read",
    "log in to continue",
    "sign in to continue",
    "subscribers only",
    "for subscribers",
    "already a subscriber",
    "create a free account to",
];

/// Finds the readable part of `html`, a page fetched from `url`. `None`
/// when the page has no readable part (mostly script): offer "Save as
/// PDF" instead.
pub fn readable(html: &str, url: &str) -> Option<Article> {
    let els = build(html);
    let gone = removed(&els);
    let site = meta(&els, &["og:site_name", "application-name"]).unwrap_or_else(|| host_of(url));
    let title_tag = els
        .iter()
        .find(|e| e.name == "title")
        .map(|e| text_of(html, e))
        .unwrap_or_default();
    let h1 = els
        .iter()
        .enumerate()
        .find(|(i, e)| e.name == "h1" && !gone[*i])
        .map(|(_, e)| text_of(html, e))
        .unwrap_or_default();
    let mut title = meta(&els, &["og:title", "twitter:title"])
        .or_else(|| (!h1.is_empty()).then(|| h1.clone()))
        .unwrap_or(title_tag);
    // "Title | Site" and "Title - Site".
    for sep in [" | ", " – ", " — ", " - ", " :: "] {
        if let Some((head, tail)) = title.rsplit_once(sep)
            && head.chars().count() >= 10
            && (tail.to_lowercase().contains(&site.to_lowercase())
                || site.to_lowercase().contains(&tail.trim().to_lowercase()))
        {
            title = head.trim().to_owned();
            break;
        }
    }
    let author = meta(&els, &["author", "article:author", "byl"]).or_else(|| {
        els.iter()
            .enumerate()
            .find(|(i, e)| {
                !gone[*i]
                    && (attr_of(&e.raw, "rel").as_deref() == Some("author")
                        || names(&e.raw).contains("byline")
                        || attr_of(&e.raw, "itemprop").as_deref() == Some("author"))
            })
            .map(|(_, e)| text_of(html, e))
            .filter(|t| !t.is_empty() && t.chars().count() < 100)
            .map(|t| {
                t.trim_start_matches("By ")
                    .trim_start_matches("by ")
                    .to_owned()
            })
    });
    let published = meta(
        &els,
        &["article:published_time", "datepublished", "date", "dc.date"],
    )
    .or_else(|| {
        els.iter()
            .find(|e| e.name == "time")
            .and_then(|e| attr_of(&e.raw, "datetime"))
    });
    let html_el = els.iter().find(|e| e.name == "html");
    let rtl = html_el.is_some_and(|e| {
        attr_of(&e.raw, "dir").is_some_and(|d| d.eq_ignore_ascii_case("rtl"))
            || attr_of(&e.raw, "lang").is_some_and(|l| {
                let l = l.to_lowercase();
                ["ar", "he", "fa", "ur"]
                    .iter()
                    .any(|p| l == *p || l.starts_with(&format!("{p}-")))
            })
    });
    let pick = best(&els, &gone)?;
    // Take the parent when the best container is one of several similar
    // siblings (a story split over sections).
    let mut pick = pick;
    if let Some(p) = els[pick].parent
        && p != 0
        && !gone[p]
        && !matches!(els[p].name.as_str(), "body" | "html")
    {
        let siblings_text: usize = els[p]
            .children
            .iter()
            .filter(|c| !gone[**c] && **c != pick && els[**c].name == els[pick].name)
            .map(|c| els[*c].all_len)
            .sum();
        if siblings_text * 2 > els[pick].all_len {
            pick = p;
        }
    }
    let fragment = cleaned(html, &els, &gone, pick);
    let text = collapse(&crate::epub::html::to_text(&fragment));
    if text.chars().count() < MIN_TEXT {
        return None;
    }
    let lower = html.to_lowercase();
    let partial = text.chars().count() < 2500 && PAYWALL.iter().any(|w| lower.contains(w));
    Some(Article {
        title: collapse(&title),
        author,
        published,
        site,
        rtl,
        html: fragment,
        text,
        partial,
    })
}

/// Turns the readable part into Markdown. Pictures are handed to
/// `picture(absolute url, alt)`, which returns the Markdown target to
/// write (a `_media/` file) or `None` to keep the web address.
pub fn article_markdown(
    article: &Article,
    url: &str,
    picture: &mut dyn FnMut(&str) -> Option<String>,
) -> String {
    struct R<'a> {
        url: &'a str,
        picture: &'a mut dyn FnMut(&str) -> Option<String>,
    }
    impl Resolve for R<'_> {
        fn embed(&mut self, tag: &Tag) -> Option<String> {
            let src = tag
                .attr("src")
                .or_else(|| tag.attr("data-src"))
                .filter(|s| !s.trim().is_empty())?;
            let abs = absolute(self.url, src);
            if abs.starts_with("data:") {
                return None;
            }
            let alt = tag.attr("alt").unwrap_or("").replace(['[', ']'], "");
            let target = (self.picture)(&abs).unwrap_or_else(|| abs.clone());
            Some(format!("![{alt}](<{target}>)"))
        }

        fn link(&mut self, href: &str, _text: &str) -> Option<String> {
            let lower = href.trim().to_lowercase();
            if lower.starts_with("javascript:") || lower.is_empty() {
                return None;
            }
            Some(absolute(self.url, href))
        }
    }
    let mut r = R { url, picture };
    let converted = to_md::to_markdown(&article.html, &mut r);
    let mut md = converted.markdown.trim().to_owned();
    // The title is the note's own heading.
    let first = md
        .lines()
        .next()
        .unwrap_or("")
        .trim_start_matches('#')
        .trim();
    if md.starts_with('#') && collapse(first).eq_ignore_ascii_case(&article.title) {
        md = md
            .split_once('\n')
            .map_or("", |(_, r)| r)
            .trim_start()
            .to_owned();
    }
    md
}

fn yaml_value(s: &str) -> String {
    serde_json::to_string(s).unwrap_or_else(|_| "\"\"".into())
}

/// The whole note: properties, the title as `# heading`, the article.
pub fn note_text(article: &Article, url: &str, saved: &str, body: &str) -> String {
    let mut props = format!(
        "---\nsource: {}\nsite: {}\nsaved: {saved}\n",
        yaml_value(url),
        yaml_value(&article.site)
    );
    if let Some(a) = &article.author {
        props.push_str(&format!("author: {}\n", yaml_value(a)));
    }
    if let Some(p) = &article.published {
        props.push_str(&format!("published: {}\n", yaml_value(p)));
    }
    if article.rtl {
        props.push_str("dir: rtl\n");
    }
    props.push_str("---\n");
    format!("{props}# {}\n\n{}\n", article.title, body.trim_end())
}

/// Synced setting per web note: its paragraphs as fetched last time
/// (`web-fetch:<item id>`, a JSON list of short hashes).
pub(crate) const FETCH_KEY_PREFIX: &str = "web-fetch:";

/// What "Save as note" made.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WebNote {
    pub path: String,
    pub title: String,
    /// Only what an anonymous visitor sees was saved (login or paywall).
    pub partial: bool,
    pub pictures: u32,
    /// Pictures that could not be fetched; their web address was kept.
    pub missing_pictures: u32,
}

/// Why a page could not be saved as a note.
pub fn no_readable_part() -> Error {
    Error::InvalidArgument(
        "no-readable-part: the page has no readable text; save it as a PDF instead".into(),
    )
}

fn picture_ext(url: &str, content_type: &str) -> &'static str {
    let ct = content_type.to_lowercase();
    let u = url.to_lowercase();
    let path = u.split(['?', '#']).next().unwrap_or("");
    if ct.contains("png") || path.ends_with(".png") {
        "png"
    } else if ct.contains("gif") || path.ends_with(".gif") {
        "gif"
    } else if ct.contains("webp") || path.ends_with(".webp") {
        "webp"
    } else if ct.contains("svg") || path.ends_with(".svg") {
        "svg"
    } else {
        "jpg"
    }
}

impl Library {
    /// The note's text from a fetched page, with its pictures saved into
    /// `parent/_media/` when `pictures` is on (same picture, same file).
    /// Returns the text and the pictures saved and missed.
    fn web_note_text(
        &self,
        url: &str,
        page: &Fetched,
        parent: &str,
        pictures: bool,
        fetcher: &dyn PageFetcher,
    ) -> Result<(Article, String, u32, u32)> {
        let html = String::from_utf8_lossy(&page.bytes).into_owned();
        let article = readable(&html, &page.url).ok_or_else(no_readable_part)?;
        let media_rel = paths::join(parent, crate::study::ink::MEDIA_DIR);
        let media_abs = paths::fs_path(self.root(), &media_rel);
        let mut saved = 0u32;
        let mut missing = 0u32;
        let mut bytes = 0usize;
        let mut done: HashMap<String, String> = HashMap::new();
        let mut picture = |abs: &str| -> Option<String> {
            if !pictures {
                return None;
            }
            if let Some(t) = done.get(abs) {
                return Some(t.clone());
            }
            // Only public addresses, and a page can't ask for more than its share.
            if check_web_url(abs).is_err() || saved >= MAX_PICTURES || bytes >= MAX_PICTURE_BYTES {
                missing += 1;
                return None;
            }
            match fetcher.get(abs, MAX_PICTURE.min(MAX_PICTURE_BYTES - bytes)) {
                Ok(f) if !f.bytes.is_empty() => {
                    bytes += f.bytes.len();
                    let hash = crate::util::hex(&blake3::hash(&f.bytes).as_bytes()[..6]);
                    let name = format!("web-{hash}.{}", picture_ext(abs, &f.content_type));
                    let file = media_abs.join(&name);
                    let written = file.is_file()
                        || (std::fs::create_dir_all(&media_abs).is_ok()
                            && crate::util::write_atomic(&file, &f.bytes).is_ok());
                    if !written {
                        missing += 1;
                        return None;
                    }
                    saved += 1;
                    let target = format!("{}/{name}", crate::study::ink::MEDIA_DIR);
                    done.insert(abs.to_owned(), target.clone());
                    Some(target)
                }
                _ => {
                    missing += 1;
                    None
                }
            }
        };
        let body = article_markdown(&article, &page.url, &mut picture);
        let text = note_text(&article, url, &crate::ai::summary::today(), &body);
        Ok((article, text, saved, missing))
    }

    /// "Save as note": fetches `url` once, keeps its readable part as a
    /// Markdown note in `parent`, and its pictures in `parent/_media/`
    /// when `pictures` is on. Fails with "no-readable-part" for pages that
    /// are mostly script (offer "Save as PDF"), and with "network: …"
    /// when the page could not be fetched (keep the link with
    /// [`Library::queue_web_page`]).
    pub fn save_web_note(
        &self,
        url: &str,
        parent: &str,
        pictures: bool,
        fetcher: &dyn PageFetcher,
    ) -> Result<WebNote> {
        let parent = if parent.is_empty() {
            String::new()
        } else {
            paths::normalize(parent)?
        };
        check_web_url(url)?;
        let page = fetcher.get(url, MAX_PAGE)?;
        let (article, text, saved, missing) =
            self.web_note_text(url, &page, &parent, pictures, fetcher)?;
        let title = if article.title.is_empty() {
            host_of(url)
        } else {
            article.title.clone()
        };
        let item = self.create_note(&parent, &crate::util::safe_file_stem(&title))?;
        self.edit_text(&item.path, |_| Some(text.clone()))?;
        self.keep_fetch_hashes(&item.path, &text)?;
        Ok(WebNote {
            path: item.path,
            title,
            partial: article.partial,
            pictures: saved,
            missing_pictures: missing,
        })
    }

    /// "Refresh from the web": the note's text as it would be now, for
    /// the comparison (ORG-12) before replacing it. The note itself is not
    /// changed here.
    pub fn refresh_web_note(
        &self,
        path: &str,
        pictures: bool,
        fetcher: &dyn PageFetcher,
    ) -> Result<String> {
        let rel = paths::normalize(path)?;
        let abs = paths::fs_path(self.root(), &rel);
        let text = std::fs::read_to_string(&abs).map_err(|e| Error::Io {
            path: abs.clone(),
            source: e,
        })?;
        let url = source_of(&text)
            .ok_or_else(|| Error::InvalidArgument("the note has no source address".into()))?;
        // The address comes from the note, which may have synced from anywhere.
        check_web_url(&url)?;
        let page = fetcher.get(&url, MAX_PAGE)?;
        let parent = paths::parent(&rel).to_owned();
        let (_, fresh, _, _) = self.web_note_text(&url, &page, &parent, pictures, fetcher)?;
        Ok(fresh)
    }

    /// "Update the note" (DOC-16): the note with only the paragraphs the
    /// page changed updated, its highlights and the person's own writing
    /// kept (see [`super::webmerge`]). The note itself is not changed here:
    /// the app compares (ORG-12), then puts `text` in the open note with
    /// `Note::set_text_in_parts`, one undo step.
    pub fn merge_web_note(
        &self,
        path: &str,
        pictures: bool,
        fetcher: &dyn PageFetcher,
    ) -> Result<super::webmerge::WebRefresh> {
        let rel = paths::normalize(path)?;
        let fresh = self.refresh_web_note(&rel, pictures, fetcher)?;
        let current = self.current_text(&rel)?;
        let fetched = self.fetch_hashes(&rel);
        let merged = super::webmerge::merge(&current, &fresh, fetched.as_deref());
        // Kept now: should the person not put the update in, a later one
        // only keeps more, never drops their writing.
        self.keep_fetch_hashes(&rel, &fresh)?;
        Ok(merged)
    }

    fn fetch_key(&self, rel: &str) -> Option<String> {
        self.item_id(rel)
            .map(|id| format!("{FETCH_KEY_PREFIX}{id}"))
    }

    /// The page's paragraphs as fetched last time, as short hashes; `None`
    /// for a note saved before they were kept. A synced setting per note.
    fn fetch_hashes(&self, rel: &str) -> Option<Vec<String>> {
        let key = self.fetch_key(rel)?;
        let value = self.setting(&key).ok()??;
        serde_json::from_str(&value).ok()
    }

    fn keep_fetch_hashes(&self, rel: &str, fetched: &str) -> Result<()> {
        let Some(key) = self.fetch_key(rel) else {
            return Ok(());
        };
        let hashes = super::webmerge::fetch_hashes(fetched);
        let value =
            serde_json::to_string(&hashes).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        self.set_setting(&key, &value)
    }

    /// "Download pictures": on unless turned off. Synced.
    pub fn web_pictures(&self) -> bool {
        crate::templates::setting_bool(self, PICTURES_KEY, true)
    }

    pub fn set_web_pictures(&self, on: bool) -> Result<()> {
        self.set_setting(PICTURES_KEY, if on { "true" } else { "false" })
    }

    fn pending_file(&self) -> Result<std::path::PathBuf> {
        self.data_dir()
            .map(|d| d.join("web-pending.json"))
            .ok_or_else(|| Error::InvalidArgument("this library keeps no device data".into()))
    }

    /// No network: keeps the link to save when the device is online
    /// again. Device data, never synced.
    pub fn queue_web_page(&self, url: &str, parent: &str) -> Result<()> {
        let mut list = self.pending_web_pages();
        if !list.iter().any(|p| p.url == url && p.parent == parent) {
            list.push(PendingPage {
                url: url.to_owned(),
                parent: parent.to_owned(),
            });
        }
        self.store_pending(&list)
    }

    /// The links waiting for the network, oldest first.
    pub fn pending_web_pages(&self) -> Vec<PendingPage> {
        self.pending_file()
            .ok()
            .and_then(|f| std::fs::read(f).ok())
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default()
    }

    fn store_pending(&self, list: &[PendingPage]) -> Result<()> {
        let file = self.pending_file()?;
        if let Some(dir) = file.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let bytes = serde_json::to_vec(list).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        crate::util::write_atomic(&file, &bytes)
    }

    /// Saves the waiting links now. Links that still fail for the network
    /// stay; links that fail otherwise are dropped and reported.
    pub fn save_pending_web_pages(
        &self,
        pictures: bool,
        fetcher: &dyn PageFetcher,
    ) -> Result<Vec<std::result::Result<WebNote, (PendingPage, String)>>> {
        let mut left = Vec::new();
        let mut out = Vec::new();
        for p in self.pending_web_pages() {
            match self.save_web_note(&p.url, &p.parent, pictures, fetcher) {
                Ok(note) => out.push(Ok(note)),
                Err(e) if e.to_string().contains("network: ") => left.push(p),
                Err(e) => out.push(Err((p, e.to_string()))),
            }
        }
        self.store_pending(&left)?;
        Ok(out)
    }
}

/// A link kept while there was no network.
#[derive(Clone, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub struct PendingPage {
    pub url: String,
    pub parent: String,
}

/// The `source:` property of a web note.
pub fn source_of(text: &str) -> Option<String> {
    let mut lines = text.lines();
    if lines.next() != Some("---") {
        return None;
    }
    lines
        .take_while(|l| *l != "---")
        .find_map(|l| l.strip_prefix("source:"))
        .map(|v| v.trim().trim_matches('"').to_owned())
        .filter(|u| u.starts_with("http"))
}
