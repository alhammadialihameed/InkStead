// SPDX-License-Identifier: GPL-3.0-or-later

//! EPUB 2 and 3 (DOC-08, DOC-09): the container, the package document
//! (OPF), the spine, the table of contents (`nav.xhtml` or `toc.ncx`), the
//! cover, resources for the HarmonyOS reader, chapter text for search, and
//! Readium-style positions.
//!
//! Files are read straight from the zip and never extracted. Resource
//! paths (`href`) are paths inside the zip, `/` separated, without a
//! leading slash, optionally with a `#fragment` (for example
//! `OEBPS/text/ch01.xhtml#sec2`). That is also how the apps pass them back.

pub mod html;

use std::collections::HashMap;
use std::fs::File;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::Mutex;

use crate::error::{Error, IoContext, Result};

/// Resources bigger than this are refused (a broken or hostile file).
const MAX_RESOURCE: u64 = 256 * 1024 * 1024;
/// Characters per position, as Readium computes "page x of y" (DOC-08).
pub const CHARS_PER_POSITION: usize = 1024;

/// One spine item (a chapter file).
#[derive(Clone, Debug, PartialEq)]
pub struct SpineItem {
    pub href: String,
    pub media_type: String,
    /// `linear="no"` items (notes, covers) are not read in order.
    pub linear: bool,
}

/// One table of contents entry.
#[derive(Clone, Debug, PartialEq)]
pub struct TocEntry {
    pub title: String,
    pub level: u8,
    pub href: String,
}

/// A search hit in a chapter.
#[derive(Clone, Debug, PartialEq)]
pub struct EpubHit {
    pub href: String,
    pub snippet: String,
}

/// An open EPUB.
pub struct Epub {
    path: PathBuf,
    zip: Mutex<zip::ZipArchive<File>>,
    /// Zip folder of the package document (`OEBPS/`), with a trailing `/`
    /// or empty.
    base: String,
    pub title: String,
    pub creator: String,
    pub language: String,
    pub rtl: bool,
    pub fixed_layout: bool,
    pub spine: Vec<SpineItem>,
    manifest: HashMap<String, (String, String, String)>,
    toc_href: Option<String>,
    ncx_href: Option<String>,
    cover_href: Option<String>,
    /// Text length per spine item, filled on first use.
    lengths: Mutex<Option<Vec<usize>>>,
}

impl std::fmt::Debug for Epub {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "Epub({})", self.path.display())
    }
}

fn format_err(path: &Path, message: impl Into<String>) -> Error {
    Error::Format {
        path: path.to_owned(),
        message: message.into(),
    }
}

/// Joins a relative reference to the folder of `from` (a zip path) and
/// removes `.` and `..` segments. A fragment is kept.
pub fn resolve_href(from_dir: &str, href: &str) -> String {
    let (path, fragment) = match href.split_once('#') {
        Some((p, f)) => (p, Some(f)),
        None => (href, None),
    };
    let path = crate::text::percent_decode(path);
    let joined = if path.starts_with('/') {
        path.trim_start_matches('/').to_owned()
    } else if path.is_empty() {
        String::new()
    } else {
        format!("{from_dir}{path}")
    };
    let mut parts: Vec<&str> = Vec::new();
    for seg in joined.split('/') {
        match seg {
            "" | "." => {}
            ".." => {
                parts.pop();
            }
            s => parts.push(s),
        }
    }
    let mut out = parts.join("/");
    if let Some(f) = fragment {
        out.push('#');
        out.push_str(f);
    }
    out
}

fn dir_of(path: &str) -> String {
    match path.rfind('/') {
        Some(i) => path[..=i].to_owned(),
        None => String::new(),
    }
}

fn local<'a>(node: &roxmltree::Node<'a, '_>) -> &'a str {
    node.tag_name().name()
}

fn child_text(node: &roxmltree::Node<'_, '_>) -> String {
    node.descendants()
        .filter(|n| n.is_text())
        .filter_map(|n| n.text())
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

impl Epub {
    pub fn open(path: &Path) -> Result<Epub> {
        let file = File::open(path).at(path)?;
        let mut zip = zip::ZipArchive::new(file)
            .map_err(|e| format_err(path, format!("not an EPUB (zip): {e}")))?;
        let names: Vec<String> = zip
            .file_names()
            .filter_map(|n| n.ok().map(std::borrow::Cow::into_owned))
            .collect();
        if is_drm_protected(&mut zip, &names) {
            return Err(Error::InvalidArgument(
                "This book is DRM-protected. Inkstead can't open it.".into(),
            ));
        }
        let container = read_entry(&mut zip, "META-INF/container.xml")
            .map_err(|_| format_err(path, "META-INF/container.xml is missing"))?;
        let container = html::xml_text(&container);
        let doc = roxmltree::Document::parse(&container)
            .map_err(|e| format_err(path, format!("container.xml: {e}")))?;
        let opf_path = doc
            .descendants()
            .find(|n| local(n) == "rootfile")
            .and_then(|n| n.attribute("full-path"))
            .map(|p| resolve_href("", p))
            .ok_or_else(|| format_err(path, "container.xml names no package document"))?;
        let opf = read_entry(&mut zip, &opf_path)
            .map_err(|_| format_err(path, format!("{opf_path} is missing")))?;
        let opf = html::xml_text(&opf);
        let base = dir_of(&opf_path);
        let doc = roxmltree::Document::parse(&opf)
            .map_err(|e| format_err(path, format!("{opf_path}: {e}")))?;

        let mut title = String::new();
        let mut creator = String::new();
        let mut language = String::new();
        let mut cover_id: Option<String> = None;
        let mut fixed_layout = false;
        for n in doc.descendants().filter(|n| n.is_element()) {
            match local(&n) {
                "title" if title.is_empty() => title = child_text(&n),
                "creator" if creator.is_empty() => creator = child_text(&n),
                "language" if language.is_empty() => language = child_text(&n),
                "meta" => {
                    if n.attribute("name") == Some("cover") {
                        cover_id = n.attribute("content").map(str::to_owned);
                    }
                    if n.attribute("property") == Some("rendition:layout")
                        && child_text(&n) == "pre-paginated"
                    {
                        fixed_layout = true;
                    }
                }
                _ => {}
            }
        }
        let mut manifest = HashMap::new();
        let mut toc_href = None;
        let mut cover_href = None;
        for item in doc.descendants().filter(|n| local(n) == "item") {
            let (Some(id), Some(href)) = (item.attribute("id"), item.attribute("href")) else {
                continue;
            };
            let full = resolve_href(&base, href);
            let media = item.attribute("media-type").unwrap_or("").to_owned();
            let props = item.attribute("properties").unwrap_or("").to_owned();
            if props.split_whitespace().any(|p| p == "nav") {
                toc_href = Some(full.clone());
            }
            if props.split_whitespace().any(|p| p == "cover-image") {
                cover_href = Some(full.clone());
            }
            manifest.insert(id.to_owned(), (full, media, props));
        }
        if cover_href.is_none()
            && let Some(id) = cover_id
        {
            cover_href = manifest.get(&id).map(|m| m.0.clone());
        }
        let spine_node = doc.descendants().find(|n| local(n) == "spine");
        let mut spine = Vec::new();
        let mut ncx_href = None;
        let mut rtl = false;
        if let Some(s) = spine_node {
            rtl = s.attribute("page-progression-direction") == Some("rtl");
            if let Some(toc) = s.attribute("toc") {
                ncx_href = manifest.get(toc).map(|m| m.0.clone());
            }
            for item in s.children().filter(|n| local(n) == "itemref") {
                let Some(m) = item.attribute("idref").and_then(|id| manifest.get(id)) else {
                    continue;
                };
                spine.push(SpineItem {
                    href: m.0.clone(),
                    media_type: m.1.clone(),
                    linear: item.attribute("linear") != Some("no"),
                });
            }
        }
        if ncx_href.is_none() {
            ncx_href = manifest
                .values()
                .find(|m| m.1 == "application/x-dtbncx+xml")
                .map(|m| m.0.clone());
        }
        if spine.is_empty() {
            return Err(format_err(path, "the book has no chapters (empty spine)"));
        }
        let lang = language.to_lowercase();
        if ["ar", "he", "fa", "ur", "yi"]
            .iter()
            .any(|l| lang == *l || lang.starts_with(&format!("{l}-")))
        {
            rtl = true;
        }
        Ok(Epub {
            path: path.to_owned(),
            zip: Mutex::new(zip),
            base,
            title,
            creator,
            language,
            rtl,
            fixed_layout,
            spine,
            manifest,
            toc_href,
            ncx_href,
            cover_href,
            lengths: Mutex::new(None),
        })
    }

    /// The package document's folder inside the zip.
    pub fn base(&self) -> &str {
        &self.base
    }

    /// A resource by zip path (`#fragment` and percent escapes allowed).
    pub fn resource(&self, href: &str) -> Result<Vec<u8>> {
        let path = resolve_href("", href.trim_start_matches('/'));
        let path = path.split('#').next().unwrap_or("");
        let mut zip = self.zip.lock().unwrap_or_else(|e| e.into_inner());
        read_entry(&mut zip, path).map_err(|_| Error::NotFound(format!("{path} in the book")))
    }

    /// The media type of a resource from the manifest, if listed.
    pub fn media_type(&self, href: &str) -> Option<String> {
        let path = href.split('#').next().unwrap_or("");
        self.manifest
            .values()
            .find(|m| m.0 == path)
            .map(|m| m.1.clone())
    }

    /// The cover image, if the book names one.
    pub fn cover(&self) -> Option<Vec<u8>> {
        self.resource(self.cover_href.as_deref()?).ok()
    }

    /// The table of contents: `nav.xhtml` (EPUB 3), else `toc.ncx` (EPUB
    /// 2), else the spine.
    pub fn toc(&self) -> Vec<TocEntry> {
        if let Some(href) = &self.toc_href
            && let Ok(bytes) = self.resource(href)
        {
            let list = nav_toc(&String::from_utf8_lossy(&bytes), &dir_of(href));
            if !list.is_empty() {
                return list;
            }
        }
        if let Some(href) = &self.ncx_href
            && let Ok(bytes) = self.resource(href)
        {
            let list = ncx_toc(&String::from_utf8_lossy(&bytes), &dir_of(href));
            if !list.is_empty() {
                return list;
            }
        }
        self.spine
            .iter()
            .enumerate()
            .map(|(i, s)| TocEntry {
                title: format!("{}", i + 1),
                level: 0,
                href: s.href.clone(),
            })
            .collect()
    }

    /// The plain text of a spine item.
    pub fn chapter_text(&self, index: usize) -> Result<String> {
        let item = self
            .spine
            .get(index)
            .ok_or_else(|| Error::NotFound(format!("chapter {index}")))?;
        let bytes = self.resource(&item.href)?;
        Ok(html::to_text(&String::from_utf8_lossy(&bytes)))
    }

    /// Text length of each spine item in characters.
    pub fn lengths(&self) -> Vec<usize> {
        let mut slot = self.lengths.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(l) = slot.as_ref() {
            return l.clone();
        }
        let lengths: Vec<usize> = (0..self.spine.len())
            .map(|i| self.chapter_text(i).map(|t| t.chars().count()).unwrap_or(0))
            .collect();
        *slot = Some(lengths.clone());
        lengths
    }

    /// Readium-style positions: per chapter, one per 1,024 characters
    /// (at least one). Returns the first position of each chapter and the
    /// total.
    pub fn positions(&self) -> (Vec<usize>, usize) {
        let mut starts = Vec::new();
        let mut total = 0;
        for len in self.lengths() {
            starts.push(total);
            total += len.div_ceil(CHARS_PER_POSITION).max(1);
        }
        (starts, total)
    }

    /// The spine index of a resource path (fragment ignored).
    pub fn spine_index(&self, href: &str) -> Option<usize> {
        let path = resolve_href("", href.trim_start_matches('/'));
        let path = path.split('#').next().unwrap_or("");
        self.spine.iter().position(|s| s.href == path)
    }

    /// The title of the chapter that holds `href`, from the table of
    /// contents (the last entry pointing into that file), or the file
    /// name.
    pub fn chapter_title(&self, href: &str, toc: &[TocEntry]) -> String {
        let path = href.split('#').next().unwrap_or("");
        toc.iter()
            .find(|t| t.href.split('#').next() == Some(path))
            .map(|t| t.title.clone())
            .unwrap_or_else(|| path.rsplit('/').next().unwrap_or(path).to_owned())
    }

    /// Hits for `query` across the chapters, in reading order.
    pub fn search(&self, query: &str, limit: usize) -> Vec<EpubHit> {
        let needle = crate::text::fold(query.trim());
        let mut out = Vec::new();
        if needle.is_empty() {
            return out;
        }
        for (i, item) in self.spine.iter().enumerate() {
            let Ok(text) = self.chapter_text(i) else {
                continue;
            };
            let (folded, map) = crate::text::fold_with_map(&text);
            let mut from = 0;
            while let Some(pos) = folded[from..].find(&needle) {
                let start = from + pos;
                let end = start + needle.len();
                let (s, e) = (map[start], map[end.min(map.len() - 1)]);
                out.push(EpubHit {
                    href: item.href.clone(),
                    snippet: snippet(&text, s, e),
                });
                if out.len() >= limit {
                    return out;
                }
                from = end;
                while from < folded.len() && !folded.is_char_boundary(from) {
                    from += 1;
                }
                if from >= folded.len() {
                    break;
                }
            }
        }
        out
    }
}

/// Text around a match, the match between U+0002 and U+0003.
pub(crate) fn snippet(text: &str, start: usize, end: usize) -> String {
    let before: String = {
        let head = &text[..start];
        let chars: Vec<char> = head.chars().collect();
        chars[chars.len().saturating_sub(40)..].iter().collect()
    };
    let after: String = text[end..].chars().take(40).collect();
    let clean = |s: &str| s.replace(['\n', '\r', '\t'], " ");
    format!(
        "{}\u{2}{}\u{3}{}",
        clean(&before).trim_start(),
        clean(&text[start..end]),
        clean(&after).trim_end()
    )
}

fn read_entry(zip: &mut zip::ZipArchive<File>, name: &str) -> Result<Vec<u8>> {
    let mut entry = zip
        .by_name(name)
        .map_err(|_| Error::NotFound(name.to_owned()))?;
    if entry.size() > MAX_RESOURCE {
        return Err(Error::InvalidArgument(format!("{name} is too large")));
    }
    let mut out = Vec::with_capacity(entry.size() as usize);
    entry
        .read_to_end(&mut out)
        .map_err(|e| Error::InvalidArgument(format!("{name}: {e}")))?;
    Ok(out)
}

/// Adobe ADEPT, Apple FairPlay and Readium LCP leave these traces. Font
/// obfuscation (IDPF and Adobe) is not DRM.
fn is_drm_protected(zip: &mut zip::ZipArchive<File>, names: &[String]) -> bool {
    if names.iter().any(|n| {
        n == "META-INF/rights.xml" || n == "META-INF/license.lcpl" || n == "META-INF/sinf.xml"
    }) {
        return true;
    }
    let Ok(bytes) = read_entry(zip, "META-INF/encryption.xml") else {
        return false;
    };
    let text = String::from_utf8_lossy(&bytes);
    text.match_indices("Algorithm=\"").any(|(i, m)| {
        let rest = &text[i + m.len()..];
        let alg = rest.split('"').next().unwrap_or("");
        !(alg == "http://www.idpf.org/2008/embedding" || alg == "http://ns.adobe.com/pdf/enc#RC")
            && !alg.contains("xmldsig")
    })
}

fn nav_toc(xhtml: &str, dir: &str) -> Vec<TocEntry> {
    let text = html::xml_text(xhtml.as_bytes());
    let Ok(doc) = roxmltree::Document::parse(&text) else {
        return Vec::new();
    };
    let nav = doc
        .descendants()
        .filter(|n| local(n) == "nav")
        .find(|n| {
            n.attributes()
                .any(|a| a.name() == "type" && a.value().split_whitespace().any(|v| v == "toc"))
        })
        .or_else(|| doc.descendants().find(|n| local(n) == "nav"));
    let Some(nav) = nav else {
        return Vec::new();
    };
    let Some(list) = nav.children().find(|n| local(n) == "ol") else {
        return Vec::new();
    };
    let mut out = Vec::new();
    nav_list(&list, 0, dir, &mut out);
    out
}

fn nav_list(list: &roxmltree::Node<'_, '_>, level: u8, dir: &str, out: &mut Vec<TocEntry>) {
    if level > 16 {
        return;
    }
    for li in list.children().filter(|n| local(n) == "li") {
        let link = li
            .children()
            .find(|n| local(n) == "a" || local(n) == "span");
        if let Some(a) = link {
            let href = a
                .attribute("href")
                .map(|h| resolve_href(dir, h))
                .unwrap_or_default();
            out.push(TocEntry {
                title: child_text(&a),
                level,
                href,
            });
        }
        if let Some(sub) = li.children().find(|n| local(n) == "ol") {
            nav_list(&sub, level + 1, dir, out);
        }
    }
}

fn ncx_toc(ncx: &str, dir: &str) -> Vec<TocEntry> {
    let text = html::xml_text(ncx.as_bytes());
    let Ok(doc) = roxmltree::Document::parse(&text) else {
        return Vec::new();
    };
    let Some(map) = doc.descendants().find(|n| local(n) == "navMap") else {
        return Vec::new();
    };
    let mut out = Vec::new();
    ncx_points(&map, 0, dir, &mut out);
    out
}

fn ncx_points(parent: &roxmltree::Node<'_, '_>, level: u8, dir: &str, out: &mut Vec<TocEntry>) {
    if level > 16 {
        return;
    }
    for point in parent.children().filter(|n| local(n) == "navPoint") {
        let title = point
            .children()
            .find(|n| local(n) == "navLabel")
            .map(|l| child_text(&l))
            .unwrap_or_default();
        let href = point
            .children()
            .find(|n| local(n) == "content")
            .and_then(|c| c.attribute("src"))
            .map(|s| resolve_href(dir, s))
            .unwrap_or_default();
        out.push(TocEntry { title, level, href });
        ncx_points(&point, level + 1, dir, out);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn resolves_relative_hrefs() {
        assert_eq!(
            resolve_href("OEBPS/text/", "../img/a.png"),
            "OEBPS/img/a.png"
        );
        assert_eq!(
            resolve_href("OEBPS/", "ch%201.xhtml#p2"),
            "OEBPS/ch 1.xhtml#p2"
        );
        assert_eq!(resolve_href("", "/OEBPS/x.xhtml"), "OEBPS/x.xhtml");
        assert_eq!(resolve_href("a/", "./b/../c.xhtml"), "a/c.xhtml");
    }

    #[test]
    fn snippet_marks_the_match() {
        let text = "The cell is the smallest unit of life.";
        let s = text.find("smallest").unwrap();
        assert_eq!(
            snippet(text, s, s + 8),
            "The cell is the \u{2}smallest\u{3} unit of life."
        );
    }
}
