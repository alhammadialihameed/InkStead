// SPDX-License-Identifier: GPL-3.0-or-later

//! Evernote export (`.enex`, ORG-19 step 6): one notebook per file, every
//! note a Markdown file with its tags and dates in the front matter and its
//! attachments next to it.
//!
//! The file is read as a stream, so a large export does not have to fit in
//! memory: attachments are decoded from base64 straight into files while
//! their MD5 is computed, which is how a note's `<en-media hash="...">`
//! finds them. A note's text is converted when its end tag is reached,
//! because the attachments follow the text.

use std::collections::{HashMap, HashSet};
use std::fs;
use std::io::{BufReader, BufWriter, Write as _};
use std::path::{Path, PathBuf};

use md5::{Digest as _, Md5};
use quick_xml::Reader;
use quick_xml::events::Event;

use super::apps::{
    FrontValue, destination, embed, extension_for, front_matter, is_image_name, place_attachment,
    report_skipped, reserve_note, tag_name, write_note,
};
use super::html::{Resolve, Tag, to_markdown};
use super::import::{ImportIssueKind, ImportReport};
use crate::error::{Error, IoContext, Result};
use crate::relink::encode_destination;
use crate::text::nfc;

/// Reads the export at `path` into the folder `top`.
pub(super) fn read(path: &Path, top: &Path, report: &mut ImportReport) -> Result<()> {
    let file = fs::File::open(path).at(path)?;
    let tmp = top.with_file_name("res");
    fs::create_dir_all(&tmp).at(&tmp)?;
    let mut reader = Reader::from_reader(BufReader::with_capacity(1 << 16, file));
    let bad = |message: String| Error::Format {
        path: path.to_owned(),
        message,
    };
    let mut state = State::new(top, tmp);
    let mut buf = Vec::new();
    loop {
        let event = reader
            .read_event_into(&mut buf)
            .map_err(|e| bad(format!("not an Evernote export: {e}")))?;
        match event {
            Event::Start(e) => {
                let name = e.local_name().as_ref().to_owned();
                if state.path.is_empty() && name != "en-export" {
                    return Err(bad("not an Evernote export".into()));
                }
                state.start(&name)?;
            }
            Event::Empty(e) => {
                let name = e.local_name().as_ref().to_owned();
                if state.path.is_empty() {
                    return Err(bad("not an Evernote export".into()));
                }
                state.start(&name)?;
                state.end(report)?;
            }
            Event::End(_) => state.end(report)?,
            Event::Text(e) => state.text(&e.xml10_content())?,
            Event::CData(e) => state.text(&e.into_inner())?,
            Event::GeneralRef(e) => {
                let c = match e.resolve_char_ref() {
                    Ok(Some(c)) => Some(c),
                    _ => match &*e {
                        "amp" => Some('&'),
                        "lt" => Some('<'),
                        "gt" => Some('>'),
                        "quot" => Some('"'),
                        "apos" => Some('\''),
                        _ => None,
                    },
                };
                match c {
                    Some(c) => state.text(c.encode_utf8(&mut [0; 4]))?,
                    None => state.text(&format!("&{};", &*e))?,
                }
            }
            Event::Eof => break,
            _ => {}
        }
        buf.clear();
    }
    if !state.seen_root {
        return Err(bad("not an Evernote export".into()));
    }
    state.fix_links(report)?;
    let _ = fs::remove_dir_all(&state.tmp);
    Ok(())
}

#[derive(Default)]
struct Note {
    title: String,
    content: String,
    created: Option<i64>,
    updated: Option<i64>,
    tags: Vec<String>,
    author: String,
    source_url: String,
    latitude: String,
    longitude: String,
    resources: Vec<Resource>,
    tasks: Vec<(String, bool)>,
}

#[derive(Default)]
struct Resource {
    /// MD5 of the data, lowercase hex.
    hash: String,
    temp: PathBuf,
    mime: String,
    file_name: String,
    /// The data could not be decoded.
    broken: bool,
}

/// A link to another note of the export, settled once all titles are known.
struct NoteLink {
    placeholder: String,
    href: String,
    text: String,
}

struct State<'a> {
    top: &'a Path,
    tmp: PathBuf,
    path: Vec<String>,
    seen_root: bool,
    note: Option<Note>,
    resource: Option<Resource>,
    task: Option<(String, bool)>,
    text: String,
    data: Option<DataSink>,
    temp_count: u32,
    /// Note file names by lowercase title, the first note of each title.
    titles: HashMap<String, String>,
    links: Vec<(String, Vec<NoteLink>)>,
    link_count: u32,
}

impl<'a> State<'a> {
    fn new(top: &'a Path, tmp: PathBuf) -> Self {
        State {
            top,
            tmp,
            path: Vec::new(),
            seen_root: false,
            note: None,
            resource: None,
            task: None,
            text: String::new(),
            data: None,
            temp_count: 0,
            titles: HashMap::new(),
            links: Vec::new(),
            link_count: 0,
        }
    }

    fn parent(&self) -> Option<&str> {
        self.path.iter().rev().nth(1).map(String::as_str)
    }

    fn start(&mut self, name: &str) -> Result<()> {
        self.path.push(name.to_owned());
        self.text.clear();
        match name {
            "en-export" if self.path.len() == 1 => self.seen_root = true,
            "note" if self.path.len() == 2 => self.note = Some(Note::default()),
            "resource" if self.note.is_some() => self.resource = Some(Resource::default()),
            "task" if self.note.is_some() => self.task = Some((String::new(), false)),
            "data" if self.resource.is_some() && self.parent() == Some("resource") => {
                self.temp_count += 1;
                let temp = self.tmp.join(self.temp_count.to_string());
                let file = fs::File::create(&temp).at(&temp)?;
                if let Some(r) = self.resource.as_mut() {
                    r.temp = temp;
                }
                self.data = Some(DataSink::new(file));
            }
            _ => {}
        }
        Ok(())
    }

    fn text(&mut self, text: &str) -> Result<()> {
        if let Some(sink) = self.data.as_mut() {
            sink.feed(text.as_bytes()).map_err(|e| Error::Io {
                path: self.tmp.clone(),
                source: e,
            })?;
        } else if self.note.is_some() {
            self.text.push_str(text);
        }
        Ok(())
    }

    fn end(&mut self, report: &mut ImportReport) -> Result<()> {
        let parent = self.parent().map(str::to_owned);
        let Some(name) = self.path.pop() else {
            return Ok(());
        };
        let text = std::mem::take(&mut self.text);
        let value = text.trim().to_owned();
        match (parent.as_deref(), name.as_str()) {
            (Some("resource"), "data") => {
                if let Some(sink) = self.data.take() {
                    let (hash, ok) = sink.finish().map_err(|e| Error::Io {
                        path: self.tmp.clone(),
                        source: e,
                    })?;
                    if let Some(r) = self.resource.as_mut() {
                        r.hash = hash;
                        r.broken = !ok;
                    }
                }
            }
            (Some("resource"), "mime") => {
                if let Some(r) = self.resource.as_mut() {
                    r.mime = value;
                }
            }
            (Some("resource-attributes"), "file-name") => {
                if let Some(r) = self.resource.as_mut() {
                    r.file_name = value;
                }
            }
            (Some("note"), "resource") => {
                if let (Some(r), Some(n)) = (self.resource.take(), self.note.as_mut()) {
                    n.resources.push(r);
                }
            }
            (Some("task"), "title") => {
                if let Some(t) = self.task.as_mut() {
                    t.0 = value;
                }
            }
            (Some("task"), "taskStatus") => {
                if let Some(t) = self.task.as_mut() {
                    t.1 = value.eq_ignore_ascii_case("completed");
                }
            }
            (Some("note"), "task") => {
                if let (Some(t), Some(n)) = (self.task.take(), self.note.as_mut()) {
                    n.tasks.push(t);
                }
            }
            (Some("note-attributes"), field) => {
                if let Some(n) = self.note.as_mut() {
                    match field {
                        "author" => n.author = value,
                        "source-url" => n.source_url = value,
                        "latitude" => n.latitude = value,
                        "longitude" => n.longitude = value,
                        _ => {}
                    }
                }
            }
            (Some("note"), field) => {
                if let Some(n) = self.note.as_mut() {
                    match field {
                        "title" => n.title = value,
                        // The ENML, kept as written.
                        "content" => n.content = text,
                        "created" => n.created = parse_date(&value),
                        "updated" => n.updated = parse_date(&value),
                        "tag" => n.tags.extend(tag_name(&value)),
                        _ => {}
                    }
                }
            }
            (Some("en-export"), "note") => {
                if let Some(note) = self.note.take() {
                    self.write(note, report)?;
                }
            }
            _ => {}
        }
        Ok(())
    }

    fn write(&mut self, note: Note, report: &mut ImportReport) -> Result<()> {
        let title = nfc(&note.title);
        let stem = reserve_note(self.top, &title)?;
        self.titles
            .entry(title.to_lowercase())
            .or_insert_with(|| stem.clone());
        let note_path = format!("{stem}.md");

        // Attachments first, so the text can point at them.
        let mut placed: Vec<(String, String, bool)> = Vec::new();
        for r in &note.resources {
            if r.broken {
                report.issue(ImportIssueKind::Unreadable, &note_path, &r.file_name);
                continue;
            }
            let ext = extension_for(&r.mime);
            let name = if r.file_name.trim().is_empty() {
                let kind = if r.mime.starts_with("image/") {
                    "Image"
                } else {
                    "Attachment"
                };
                format!("{kind}.{ext}")
            } else if crate::paths::split_ext(&r.file_name).1.is_none() {
                format!("{}.{ext}", r.file_name)
            } else {
                r.file_name.clone()
            };
            let (dest, rel) = place_attachment(self.top, &stem, &name)?;
            fs::rename(&r.temp, &dest).at(&dest)?;
            let image = r.mime.starts_with("image/") || is_image_name(&name);
            placed.push((r.hash.clone(), rel, image));
        }

        let mut resolver = Resolver {
            placed: &placed,
            used: HashSet::new(),
            links: Vec::new(),
            next_link: &mut self.link_count,
        };
        let converted = to_markdown(&note.content, &mut resolver);
        let used = resolver.used;
        let links = resolver.links;
        report_skipped(report, &note_path, &converted.skipped);

        let mut fields: Vec<(&str, FrontValue)> = Vec::new();
        if let Some(ms) = note.created {
            fields.push(("created", FrontValue::Text(crate::util::rfc3339_utc(ms))));
        }
        if let Some(ms) = note.updated {
            fields.push(("updated", FrontValue::Text(crate::util::rfc3339_utc(ms))));
        }
        if !note.tags.is_empty() {
            fields.push(("tags", FrontValue::List(note.tags.clone())));
        }
        if !note.author.is_empty() {
            fields.push(("author", FrontValue::Text(note.author.clone())));
        }
        if !note.source_url.is_empty() {
            fields.push(("source", FrontValue::Text(note.source_url.clone())));
        }
        if !note.latitude.is_empty() && !note.longitude.is_empty() {
            fields.push((
                "location",
                FrontValue::Text(format!("{}, {}", note.latitude, note.longitude)),
            ));
        }
        let mut md = if fields.is_empty() {
            String::new()
        } else {
            front_matter(&fields)
        };
        md.push_str(&converted.markdown);
        if !note.tasks.is_empty() {
            if !md.is_empty() && !md.ends_with("\n\n") {
                md.push('\n');
            }
            for (title, done) in &note.tasks {
                let mark = if *done { "x" } else { " " };
                md.push_str(&format!("- [{mark}] {}\n", title.replace('\n', " ")));
            }
        }
        // Attachments the text does not show go at the end.
        let rest: Vec<&(String, String, bool)> =
            placed.iter().filter(|p| !used.contains(&p.0)).collect();
        if !rest.is_empty() {
            if !md.is_empty() && !md.ends_with("\n\n") {
                md.push('\n');
            }
            for (_, rel, image) in rest {
                md.push_str(&embed(rel, *image));
                md.push_str("\n\n");
            }
            md.truncate(md.trim_end().len());
            md.push('\n');
        }
        write_note(self.top, &stem, &md, note.updated.or(note.created))?;
        if !links.is_empty() {
            self.links.push((stem, links));
        }
        Ok(())
    }

    /// Points links between notes of the export at the imported notes; a
    /// link to a note that is not in the export keeps its address.
    fn fix_links(&mut self, report: &mut ImportReport) -> Result<()> {
        for (stem, links) in std::mem::take(&mut self.links) {
            let path = self.top.join(format!("{stem}.md"));
            let mut text = fs::read_to_string(&path).at(&path)?;
            for link in links {
                let key = nfc(link.text.trim()).to_lowercase();
                let to = match self.titles.get(&key) {
                    Some(target) => encode_destination(&format!("{target}.md")),
                    None => {
                        report.issue(ImportIssueKind::AppLink, &format!("{stem}.md"), &link.text);
                        destination(&link.href)
                    }
                };
                text = text.replacen(&link.placeholder, &to, 1);
            }
            let modified = fs::metadata(&path).ok().and_then(|m| m.modified().ok());
            fs::write(&path, &text).at(&path)?;
            if let (Some(time), Ok(file)) = (modified, fs::File::options().write(true).open(&path))
            {
                let _ = file.set_modified(time);
            }
        }
        Ok(())
    }
}

struct Resolver<'p> {
    /// Hash, path in the import, picture or not.
    placed: &'p [(String, String, bool)],
    used: HashSet<String>,
    links: Vec<NoteLink>,
    next_link: &'p mut u32,
}

impl Resolve for Resolver<'_> {
    fn embed(&mut self, tag: &Tag) -> Option<String> {
        let hash = tag.attr("hash")?.trim().to_lowercase();
        let (_, rel, image) = self.placed.iter().find(|p| p.0 == hash)?;
        self.used.insert(hash);
        Some(embed(rel, *image))
    }

    fn link(&mut self, href: &str, text: &str) -> Option<String> {
        let lower = href.to_lowercase();
        if lower.starts_with("javascript:") {
            return None;
        }
        if is_note_link(&lower) {
            *self.next_link += 1;
            let placeholder = format!("inkstead-evernote-link-{}", self.next_link);
            self.links.push(NoteLink {
                placeholder: placeholder.clone(),
                href: href.to_owned(),
                text: text.to_owned(),
            });
            return Some(placeholder);
        }
        Some(destination(href))
    }
}

/// A link to an Evernote note: `evernote:///view/...` or a web link to a
/// note in an account (`.../shard/s1/nl/...`).
fn is_note_link(lower: &str) -> bool {
    lower.starts_with("evernote:") || (lower.contains("evernote.com/") && lower.contains("/nl/"))
}

/// `20240131T081500Z` as Unix milliseconds.
fn parse_date(s: &str) -> Option<i64> {
    chrono::NaiveDateTime::parse_from_str(s.trim(), "%Y%m%dT%H%M%SZ")
        .ok()
        .map(|d| d.and_utc().timestamp_millis())
}

/// Decodes base64 as it arrives and writes the bytes to a file, computing
/// their MD5 on the way.
struct DataSink {
    out: BufWriter<fs::File>,
    md5: Md5,
    acc: u32,
    bits: u32,
    ended: bool,
    bad: bool,
    chunk: Vec<u8>,
}

impl DataSink {
    fn new(file: fs::File) -> Self {
        DataSink {
            out: BufWriter::new(file),
            md5: Md5::new(),
            acc: 0,
            bits: 0,
            ended: false,
            bad: false,
            chunk: Vec::with_capacity(1 << 15),
        }
    }

    fn feed(&mut self, text: &[u8]) -> std::io::Result<()> {
        for &c in text {
            let v = match c {
                b'A'..=b'Z' => c - b'A',
                b'a'..=b'z' => c - b'a' + 26,
                b'0'..=b'9' => c - b'0' + 52,
                b'+' | b'-' => 62,
                b'/' | b'_' => 63,
                b'=' => {
                    self.ended = true;
                    continue;
                }
                c if c.is_ascii_whitespace() => continue,
                _ => {
                    self.bad = true;
                    continue;
                }
            };
            if self.ended {
                self.bad = true;
                continue;
            }
            self.acc = (self.acc << 6) | u32::from(v);
            self.bits += 6;
            if self.bits >= 8 {
                self.bits -= 8;
                self.chunk.push((self.acc >> self.bits) as u8);
                self.acc &= (1 << self.bits) - 1;
            }
        }
        self.flush_chunk()
    }

    fn flush_chunk(&mut self) -> std::io::Result<()> {
        self.md5.update(&self.chunk);
        self.out.write_all(&self.chunk)?;
        self.chunk.clear();
        Ok(())
    }

    /// The MD5 in hex, and whether the data was valid base64.
    fn finish(mut self) -> std::io::Result<(String, bool)> {
        self.flush_chunk()?;
        self.out.flush()?;
        let hash = crate::util::hex(&self.md5.finalize());
        Ok((hash, !self.bad))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dates() {
        assert_eq!(parse_date("19700101T000001Z"), Some(1000));
        assert_eq!(parse_date("2024-01-31"), None);
    }

    #[test]
    fn base64_stream() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("x");
        let mut sink = DataSink::new(fs::File::create(&path).unwrap());
        sink.feed(b"aGVsbG8g\n  d29y").unwrap();
        sink.feed(b"bGQ=\n").unwrap();
        let (hash, ok) = sink.finish().unwrap();
        assert!(ok);
        assert_eq!(fs::read(&path).unwrap(), b"hello world");
        assert_eq!(hash, "5eb63bbbe01eeed093cb22bb8f5acdc3");
    }

    #[test]
    fn note_links() {
        assert!(is_note_link("evernote:///view/1/s1/abc/abc/"));
        assert!(is_note_link(
            "https://www.evernote.com/shard/s1/nl/123/abc-def"
        ));
        assert!(!is_note_link("https://evernote.com/blog"));
    }
}
