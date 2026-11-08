// SPDX-License-Identifier: GPL-3.0-or-later

//! OneNote saved as a web page (`.mht`, ORG-19): OneNote for Windows
//! exports a page or a section as "Single File Web Page", a MIME archive
//! (MHTML, RFC 2557) with the page's HTML and its pictures. It becomes one
//! Markdown note with the pictures as attachments.
//!
//! Handwriting is in the export only as pictures, so it comes in as
//! pictures. Other `.mht` files, from a browser or Word, are read the same
//! way.

use std::collections::HashMap;
use std::fs;
use std::path::Path;

use super::apps::{
    destination, embed, extension_for, is_image_name, report_skipped, reserve_note,
    save_attachment, write_note,
};
use super::html::{Resolve, Tag, to_markdown};
use super::import::{ImportIssueKind, ImportReport};
use crate::error::{Error, IoContext, Result};

/// An MHTML file larger than this is refused; OneNote pages are far
/// smaller.
const MAX_SIZE: u64 = 512 * 1024 * 1024;

pub(super) fn read(path: &Path, top: &Path, report: &mut ImportReport) -> Result<()> {
    let size = fs::metadata(path).at(path)?.len();
    let bad = |message: &str| Error::Format {
        path: path.to_owned(),
        message: message.to_owned(),
    };
    if size > MAX_SIZE {
        return Err(bad("the web page archive is too large"));
    }
    let bytes = fs::read(path).at(path)?;
    let parts = parse(&bytes).ok_or_else(|| bad("not a web page archive (MHTML)"))?;
    let root = parts
        .iter()
        .position(|p| p.mime == "text/html")
        .ok_or_else(|| bad("the web page archive holds no page"))?;
    let html = decode_text(&parts[root].body, parts[root].charset.as_deref());
    let file_stem = path
        .file_stem()
        .map(|s| s.to_string_lossy().into_owned())
        .unwrap_or_default();

    let mut resolver = Resolver {
        top,
        note: String::new(),
        base: parts[root].location.clone(),
        parts: &parts,
        saved: HashMap::new(),
        app_links: Vec::new(),
        pending: true,
    };
    // A first pass finds the title, which names the note and its folder of
    // pictures.
    let title = {
        let mut probe = Probe;
        to_markdown(&html, &mut probe).title
    }
    .unwrap_or(file_stem);
    let stem = reserve_note(top, &title)?;
    resolver.note = stem.clone();
    resolver.pending = false;
    let converted = to_markdown(&html, &mut resolver);
    let note_path = format!("{stem}.md");
    report_skipped(report, &note_path, &converted.skipped);
    for text in &resolver.app_links {
        report.issue(ImportIssueKind::AppLink, &note_path, text);
    }
    write_note(top, &stem, &converted.markdown, None)
}

/// Resolves nothing; used to read the title.
struct Probe;

impl Resolve for Probe {
    fn embed(&mut self, _tag: &Tag) -> Option<String> {
        Some(String::new())
    }
    fn link(&mut self, _href: &str, _text: &str) -> Option<String> {
        None
    }
}

struct Resolver<'a> {
    top: &'a Path,
    note: String,
    base: Option<String>,
    parts: &'a [Part],
    /// Part index to its path in the import.
    saved: HashMap<usize, String>,
    app_links: Vec<String>,
    pending: bool,
}

impl Resolver<'_> {
    fn find(&self, src: &str) -> Option<usize> {
        let src = src.trim();
        if let Some(cid) = src.strip_prefix("cid:") {
            let cid = cid.trim_matches(['<', '>']);
            return self.parts.iter().position(|p| {
                p.id.as_deref()
                    .is_some_and(|i| i.trim_matches(['<', '>']) == cid)
            });
        }
        let wanted = normalize(src);
        let joined = self.base.as_deref().map(|b| normalize(&join(b, src)));
        if let Some(i) = self.parts.iter().position(|p| {
            p.location
                .as_deref()
                .map(normalize)
                .is_some_and(|l| l == wanted || Some(&l) == joined.as_ref())
        }) {
            return Some(i);
        }
        // Last resort: the same file name, if only one part has it.
        let name = last_segment(&wanted);
        let mut hits = self.parts.iter().enumerate().filter(|(_, p)| {
            p.location
                .as_deref()
                .is_some_and(|l| last_segment(&normalize(l)) == name)
        });
        match (hits.next(), hits.next()) {
            (Some((i, _)), None) if !name.is_empty() => Some(i),
            _ => None,
        }
    }
}

impl Resolve for Resolver<'_> {
    fn embed(&mut self, tag: &Tag) -> Option<String> {
        if self.pending {
            return None;
        }
        let src = tag.attr("src")?;
        if src.starts_with("data:") {
            return None;
        }
        let i = self.find(src)?;
        let part = &self.parts[i];
        let rel = match self.saved.get(&i) {
            Some(rel) => rel.clone(),
            None => {
                let name = part
                    .location
                    .as_deref()
                    .map(|l| percent_decode(last_segment(&normalize(l))))
                    .filter(|n| !n.is_empty())
                    .unwrap_or_else(|| format!("Image.{}", extension_for(&part.mime)));
                let name = if crate::paths::split_ext(&name).1.is_none() {
                    format!("{name}.{}", extension_for(&part.mime))
                } else {
                    name
                };
                let rel = save_attachment(self.top, &self.note, &name, &part.body).ok()?;
                self.saved.insert(i, rel.clone());
                rel
            }
        };
        let image = part.mime.starts_with("image/") || is_image_name(&rel);
        Some(embed(&rel, image))
    }

    fn link(&mut self, href: &str, text: &str) -> Option<String> {
        let lower = href.to_lowercase();
        if lower.starts_with("javascript:") {
            return None;
        }
        if lower.starts_with("onenote:") {
            self.app_links.push(text.to_owned());
            return Some(destination(href));
        }
        Some(destination(href))
    }
}

/// One part of the archive, decoded.
#[derive(Debug)]
struct Part {
    mime: String,
    charset: Option<String>,
    location: Option<String>,
    id: Option<String>,
    body: Vec<u8>,
}

/// The leaf parts of a MIME message as (content type, decoded body), for
/// Graph's `multipart/related` page content.
pub(super) fn parts(message: &[u8]) -> Vec<(String, Vec<u8>)> {
    parse(message)
        .unwrap_or_default()
        .into_iter()
        .map(|p| (p.mime, p.body))
        .collect()
}

/// Splits a MIME message into its leaf parts. `None` when it is not one.
fn parse(bytes: &[u8]) -> Option<Vec<Part>> {
    let (headers, body) = split_headers(bytes)?;
    let mut out = Vec::new();
    collect(&headers, body, &mut out, 0);
    (!out.is_empty()).then_some(out)
}

fn collect(headers: &Headers, body: &[u8], out: &mut Vec<Part>, depth: u32) {
    let (mime, params) = headers
        .get("content-type")
        .map(|v| content_type(v))
        .unwrap_or_else(|| ("text/plain".into(), HashMap::new()));
    if mime.starts_with("multipart/") {
        if depth > 4 {
            return;
        }
        let Some(boundary) = params.get("boundary") else {
            return;
        };
        for part in split_parts(body, boundary) {
            if let Some((h, b)) = split_headers(part) {
                collect(&h, b, out, depth + 1);
            }
        }
        return;
    }
    let encoding = headers
        .get("content-transfer-encoding")
        .map(|e| e.trim().to_lowercase())
        .unwrap_or_default();
    let body = match encoding.as_str() {
        "base64" => decode_base64(body),
        "quoted-printable" => decode_qp(body),
        _ => body.to_vec(),
    };
    out.push(Part {
        mime,
        charset: params.get("charset").cloned(),
        location: headers.get("content-location").map(|l| l.trim().to_owned()),
        id: headers.get("content-id").map(|l| l.trim().to_owned()),
        body,
    });
}

type Headers = HashMap<String, String>;

/// Headers (names lowercase, folded lines joined) and the body after the
/// blank line.
fn split_headers(bytes: &[u8]) -> Option<(Headers, &[u8])> {
    // Leading blank lines before the first header are allowed.
    let mut start = 0;
    while bytes[start..].starts_with(b"\r\n") || bytes[start..].starts_with(b"\n") {
        start += if bytes[start] == b'\r' { 2 } else { 1 };
    }
    let rest = &bytes[start..];
    let (end, skip) = find(rest, b"\r\n\r\n")
        .map(|i| (i, 4))
        .into_iter()
        .chain(find(rest, b"\n\n").map(|i| (i, 2)))
        .min_by_key(|(i, _)| *i)?;
    let head = String::from_utf8_lossy(&rest[..end]);
    let mut headers = Headers::new();
    let mut last: Option<String> = None;
    for line in head.lines() {
        if line.starts_with([' ', '\t']) {
            if let Some(v) = last.as_ref().and_then(|k| headers.get_mut(k)) {
                v.push(' ');
                v.push_str(line.trim());
            }
            continue;
        }
        let (k, v) = line.split_once(':')?;
        let k = k.trim().to_lowercase();
        if k.is_empty() || k.contains(' ') {
            return None;
        }
        headers
            .entry(k.clone())
            .or_insert_with(|| v.trim().to_owned());
        last = Some(k);
    }
    if headers.is_empty() {
        return None;
    }
    Some((headers, &rest[end + skip..]))
}

fn find(hay: &[u8], needle: &[u8]) -> Option<usize> {
    hay.windows(needle.len()).position(|w| w == needle)
}

/// `text/html; charset="utf-8"` as the lowercase type and its parameters.
fn content_type(value: &str) -> (String, HashMap<String, String>) {
    let mut parts = value.split(';');
    let mime = parts.next().unwrap_or("").trim().to_lowercase();
    let params = parts
        .filter_map(|p| {
            let (k, v) = p.split_once('=')?;
            Some((
                k.trim().to_lowercase(),
                v.trim().trim_matches('"').to_owned(),
            ))
        })
        .collect();
    (mime, params)
}

/// The bodies between `--boundary` lines.
fn split_parts<'b>(body: &'b [u8], boundary: &str) -> Vec<&'b [u8]> {
    let marker = format!("--{boundary}");
    let marker = marker.as_bytes();
    let mut out = Vec::new();
    let mut starts = Vec::new();
    let mut i = 0;
    while let Some(at) = find(&body[i..], marker) {
        let pos = i + at;
        let line_start = pos == 0 || body[pos - 1] == b'\n';
        i = pos + marker.len();
        if line_start {
            starts.push(pos);
        }
    }
    for (n, &s) in starts.iter().enumerate() {
        let after = s + marker.len();
        if body[after..].starts_with(b"--") {
            break;
        }
        let content = match body[after..].iter().position(|&b| b == b'\n') {
            Some(nl) => after + nl + 1,
            None => continue,
        };
        let mut end = starts.get(n + 1).copied().unwrap_or(body.len());
        // The line break before the next boundary belongs to it.
        if end > content && body[end - 1] == b'\n' {
            end -= 1;
            if end > content && body[end - 1] == b'\r' {
                end -= 1;
            }
        }
        out.push(&body[content..end.max(content)]);
    }
    out
}

fn decode_base64(body: &[u8]) -> Vec<u8> {
    let clean: String = body
        .iter()
        .filter(|b| !b.is_ascii_whitespace())
        .map(|&b| b as char)
        .collect();
    crate::util::b64_decode(&clean).unwrap_or_default()
}

fn decode_qp(body: &[u8]) -> Vec<u8> {
    let mut out = Vec::with_capacity(body.len());
    let mut i = 0;
    while i < body.len() {
        let b = body[i];
        if b == b'=' {
            // A soft line break, or an encoded byte.
            if body[i + 1..].starts_with(b"\r\n") {
                i += 3;
                continue;
            }
            if body[i + 1..].starts_with(b"\n") {
                i += 2;
                continue;
            }
            if let Some(v) = body
                .get(i + 1..i + 3)
                .and_then(|h| std::str::from_utf8(h).ok())
                .and_then(|h| u8::from_str_radix(h, 16).ok())
            {
                out.push(v);
                i += 3;
                continue;
            }
        }
        out.push(b);
        i += 1;
    }
    out
}

/// Windows-1252 bytes 0x80 to 0x9F; the rest of the range is Latin-1.
const CP1252: [u16; 32] = [
    0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039,
    0x0152, 0x8D, 0x017D, 0x8F, 0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
];

/// The page's text: UTF-8 (also with a byte order mark), UTF-16 with a
/// byte order mark, or Windows-1252 and Latin-1, which is what Office
/// writes when it does not write UTF-8.
fn decode_text(bytes: &[u8], charset: Option<&str>) -> String {
    if let Some(rest) = bytes.strip_prefix(&[0xEF, 0xBB, 0xBF]) {
        return String::from_utf8_lossy(rest).into_owned();
    }
    for (bom, le) in [([0xFF, 0xFE], true), ([0xFE, 0xFF], false)] {
        if let Some(rest) = bytes.strip_prefix(&bom) {
            let units: Vec<u16> = rest
                .chunks_exact(2)
                .map(|c| {
                    if le {
                        u16::from_le_bytes([c[0], c[1]])
                    } else {
                        u16::from_be_bytes([c[0], c[1]])
                    }
                })
                .collect();
            return String::from_utf16_lossy(&units);
        }
    }
    let charset = charset.map(str::to_lowercase).unwrap_or_default();
    let single_byte = matches!(
        charset.as_str(),
        "windows-1252" | "cp1252" | "iso-8859-1" | "latin1" | "iso-8859-15"
    );
    if !single_byte && let Ok(s) = std::str::from_utf8(bytes) {
        return s.to_owned();
    }
    bytes
        .iter()
        .map(|&b| match b {
            0x80..=0x9F => char::from_u32(u32::from(CP1252[usize::from(b - 0x80)])).unwrap_or('?'),
            _ => char::from(b),
        })
        .collect()
}

/// A location for comparing: backslashes as slashes, no case, no
/// percent-encoding of spaces.
fn normalize(location: &str) -> String {
    location
        .trim()
        .replace('\\', "/")
        .replace("%20", " ")
        .to_lowercase()
}

fn last_segment(location: &str) -> &str {
    location.rsplit('/').next().unwrap_or(location)
}

/// `src` relative to the page's location.
fn join(base: &str, src: &str) -> String {
    if src.contains("://") || src.starts_with("file:") {
        return src.to_owned();
    }
    let base = base.replace('\\', "/");
    match base.rfind('/') {
        Some(i) => format!("{}/{}", &base[..i], src.trim_start_matches("./")),
        None => src.to_owned(),
    }
}

fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%'
            && let Some(v) = s
                .get(i + 1..i + 3)
                .and_then(|h| u8::from_str_radix(h, 16).ok())
        {
            out.push(v);
            i += 3;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parts_and_encodings() {
        let mht = "MIME-Version: 1.0\r\nContent-Type: multipart/related;\r\n\tboundary=\"XX\";\r\n\ttype=\"text/html\"\r\n\r\n\
            This is a multi-part message.\r\n\r\n--XX\r\nContent-Type: text/html; charset=\"windows-1252\"\r\n\
            Content-Transfer-Encoding: quoted-printable\r\nContent-Location: file:///C:/x/Page.htm\r\n\r\n\
            <p>caf=E9 =80 a=\r\nb</p>\r\n--XX\r\nContent-Type: image/png\r\nContent-Transfer-Encoding: base64\r\n\
            Content-Location: file:///C:/x/Page_files/image001.png\r\n\r\naGVs\r\nbG8=\r\n--XX--\r\n";
        let parts = parse(mht.as_bytes()).unwrap();
        assert_eq!(parts.len(), 2);
        assert_eq!(
            decode_text(&parts[0].body, parts[0].charset.as_deref()),
            "<p>café € ab</p>"
        );
        assert_eq!(parts[1].body, b"hello");
        assert_eq!(
            join("file:///C:/x/Page.htm", "Page_files/image001.png"),
            "file:///C:/x/Page_files/image001.png"
        );
    }

    #[test]
    fn not_mime() {
        assert!(parse(b"<html><body>hi</body></html>").is_none());
        assert!(parse(b"").is_none());
    }
}
