// SPDX-License-Identifier: GPL-3.0-or-later

//! OneNote sections and notebooks (ORG-19): a section file (`.one`) or a
//! notebook package (`.onepkg`) from OneNote for Windows or Mac.
//!
//! A section becomes a folder of Markdown notes, one per page; a package
//! becomes a folder per section, and a folder per section group. Text
//! keeps its headings, lists, tables, links and tags (a To Do tag becomes
//! a task checkbox, any other tag a `#tag`); pictures and attached files
//! become attachments. The handwriting of a page becomes an Inkstead
//! notebook next to the note, with the same name and one page of vector
//! strokes, and the note links to it.
//!
//! The files are parsed by the `onenote_parser` crate ([MS-ONESTORE] and
//! [MS-ONE]); [`store`] checks the file itself first, so that a
//! password-protected section fails with a clear message instead of
//! coming in empty. The formats are described in
//! `docs/formats/note-app-import.md`.

mod package;
mod store;

#[cfg(test)]
pub(in crate::exchange) use store::build;

use std::collections::BTreeSet;
use std::fs;
use std::io::Read as _;
use std::path::Path;

use onenote_parser::Parser;
use onenote_parser::contents::{
    Content, EmbeddedFile, EmbeddedObject, FileDataStatus, Image, Ink, OutlineElement, OutlineItem,
    ParagraphStyling, RichText, Table,
};
use onenote_parser::page::{Page, PageContent};
use onenote_parser::section::{Section, SectionEntry};
use typed_path::TypedPath;

use super::apps::{
    FrontValue, destination, embed, front_matter, is_image_name, reserve_note, save_attachment,
    tag_name, write_note,
};
use super::import::{ImportIssueKind, ImportReport};
use crate::error::{Error, IoContext, Result};
use crate::import::ImportOptions;
use crate::import::model::{Dot, Line, Sheet};
use crate::ink::Tool;
use crate::paths;

/// pt per half inch, the unit of OneNote's layout offsets.
const HALF_INCH: f64 = 36.0;
/// pt per ink unit (0.01 mm).
const INK_UNIT: f64 = 72.0 / 2540.0;
/// The ink page is at least A4 and reaches this far past the last stroke.
const PAGE_MIN: (f64, f64) = (595.0, 842.0);
const PAGE_MARGIN: f64 = 36.0;
/// A picture or attached file larger than this is left out.
const MAX_ATTACHMENT: u64 = 2 * 1024 * 1024 * 1024;

/// The handwriting of one page, written as a notebook once the import's
/// folder is in place.
pub(super) struct InkPage {
    /// The folder of the note, relative to the import's top folder.
    pub folder: String,
    /// The note's name, which the notebook takes too.
    pub stem: String,
    pub sheet: Sheet,
}

/// True for the files this module reads.
pub(super) fn is_onenote_file(name: &str) -> bool {
    let lower = name.to_lowercase();
    lower.ends_with(".one") || lower.ends_with(".onepkg")
}

/// Reads a `.one` or `.onepkg` into `top`. `scratch` is an empty folder
/// for the unpacked package. Returns the handwriting still to write.
pub(super) fn read(
    path: &Path,
    top: &Path,
    scratch: &Path,
    report: &mut ImportReport,
    options: &ImportOptions,
) -> Result<Vec<InkPage>> {
    let bad = |message: String| Error::Format {
        path: path.to_owned(),
        message,
    };
    let package = path
        .extension()
        .is_some_and(|e| e.eq_ignore_ascii_case("onepkg"));
    let mut writer = Writer {
        top,
        report,
        inks: Vec::new(),
        options: *options,
    };
    if package {
        fs::create_dir_all(scratch).at(scratch)?;
        let toc = package::unpack(path, scratch)?;
        leave_out_locked(scratch, scratch, writer.report)?;
        let notebook = Parser::new()
            .parse_notebook(typed(&toc))
            .map_err(|e| bad(format!("not a OneNote notebook: {e}")))?;
        for warning in notebook.report().warnings() {
            if let Some((section, why)) = failed_section(warning.message(), scratch) {
                writer
                    .report
                    .issue(ImportIssueKind::Unreadable, &section, &why);
            }
        }
        writer.entries(notebook.entries(), "")?;
    } else {
        let file = fs::File::open(path).at(path)?;
        match store::inspect_file(&file) {
            Some(f) if f.kind == store::Kind::TableOfContents => return Err(bad(TOC.into())),
            Some(f) if f.encrypted => return Err(bad(LOCKED.into())),
            Some(f) if f.damaged => return Err(bad(DAMAGED.into())),
            _ => {}
        }
        drop(file);
        let section = Parser::new().parse_section(typed(path)).map_err(|e| {
            // A table of contents from OneDrive, which the check above
            // does not know; the parser has no other way to say so.
            let e = e.to_string();
            if e.starts_with("Not a section file") {
                bad(TOC.into())
            } else {
                bad(format!("not a OneNote section: {e}"))
            }
        })?;
        writer.section(&section, "")?;
    }
    Ok(writer.inks)
}

/// The message for a notebook's table of contents.
const TOC: &str = "this is the table of contents of a notebook, not a section: export the \
                   notebook as a OneNote package (.onepkg) or pick its .one files";

/// The message for a section whose lists point to far more than it holds.
const DAMAGED: &str = "the section is damaged: its lists point to far more than the file holds";

/// The message for a password-protected section.
const LOCKED: &str = "the section is protected with a password: remove the password in OneNote \
                      (Review, Password) and export it again";

/// Removes the password-protected sections of an unpacked package, so
/// that the parser skips them, and reports each.
fn leave_out_locked(dir: &Path, root: &Path, report: &mut ImportReport) -> Result<()> {
    let mut entries: Vec<_> = fs::read_dir(dir).at(dir)?.filter_map(|e| e.ok()).collect();
    entries.sort_by_key(|e| e.file_name());
    for entry in entries {
        let path = entry.path();
        if path.is_dir() {
            // Deleted pages, which the parser skips too.
            if entry.file_name() != RECYCLE_BIN {
                leave_out_locked(&path, root, report)?;
            }
            continue;
        }
        if !path
            .extension()
            .is_some_and(|e| e.eq_ignore_ascii_case("one"))
        {
            continue;
        }
        let facts = fs::File::open(&path)
            .ok()
            .and_then(|f| store::inspect_file(&f));
        if facts.as_ref().is_some_and(|f| f.encrypted) {
            fs::remove_file(&path).at(&path)?;
            report.issue(ImportIssueKind::Encrypted, &section_name(&path, root), "");
        } else if facts.as_ref().is_some_and(|f| f.damaged) {
            // Not given to the parser either.
            fs::remove_file(&path).at(&path)?;
            report.issue(
                ImportIssueKind::Unreadable,
                &section_name(&path, root),
                DAMAGED,
            );
        }
    }
    Ok(())
}

/// OneNote's folder of deleted pages in a notebook.
const RECYCLE_BIN: &str = "OneNote_RecycleBin";

/// The section a file stands for, as the import names it: its path in the
/// package without `.one`.
fn section_name(path: &Path, root: &Path) -> String {
    let rel = path.strip_prefix(root).unwrap_or(path);
    let rel = rel.with_extension("");
    rel.components()
        .map(|c| c.as_os_str().to_string_lossy().into_owned())
        .collect::<Vec<_>>()
        .join("/")
}

/// The section and the reason in a warning of the parser about a section
/// it could not read: "failed to import section <path>: <reason>". Other
/// warnings are about details the import does not use.
fn failed_section(message: &str, root: &Path) -> Option<(String, String)> {
    let rest = message.strip_prefix("failed to import section ")?;
    let root = root.to_string_lossy();
    let Some(i) = rest.find(".one: ") else {
        return Some((String::new(), rest.to_owned()));
    };
    let path = &rest[..i + 4];
    let rel = path.strip_prefix(root.as_ref()).unwrap_or(path);
    Some((
        section_name(Path::new(rel.trim_start_matches('/')), Path::new("")),
        rest[i + 6..].to_owned(),
    ))
}

fn typed(path: &Path) -> TypedPath<'_> {
    #[cfg(unix)]
    {
        use std::os::unix::ffi::OsStrExt;
        TypedPath::new(path.as_os_str().as_bytes(), typed_path::PathType::Unix)
    }
    #[cfg(not(unix))]
    {
        TypedPath::new(
            path.to_str().unwrap_or_default().as_bytes(),
            typed_path::PathType::Windows,
        )
    }
}

struct Writer<'a> {
    top: &'a Path,
    report: &'a mut ImportReport,
    inks: Vec<InkPage>,
    options: ImportOptions,
}

impl Writer<'_> {
    /// Sections and section groups of a notebook, each as a folder in
    /// `folder` (relative to the top).
    fn entries(&mut self, entries: &[SectionEntry], folder: &str) -> Result<()> {
        for entry in entries {
            let (name, group) = match entry {
                SectionEntry::Section(s) => (s.display_name(), None),
                SectionEntry::SectionGroup(g) => (g.display_name(), Some(g)),
            };
            if !self.options.keep_folders {
                // Everything into the one new folder.
                match (entry, group) {
                    (SectionEntry::Section(s), _) => self.section(s, folder)?,
                    (_, Some(g)) => self.entries(g.entries(), folder)?,
                    _ => {}
                }
                continue;
            }
            let dir = self.top.join(folder);
            let name = short(name);
            let stem = crate::util::safe_file_stem(if name.is_empty() { "Section" } else { &name });
            let child = crate::util::unique_name(&dir, &stem, "")?;
            let path = dir.join(&child);
            fs::create_dir_all(&path).at(&path)?;
            let rel = paths::join(folder, &child);
            match (entry, group) {
                (SectionEntry::Section(s), _) => self.section(s, &rel)?,
                (_, Some(g)) => self.entries(g.entries(), &rel)?,
                _ => {}
            }
        }
        Ok(())
    }

    /// The pages of a section as notes in `folder`.
    fn section(&mut self, section: &Section, folder: &str) -> Result<()> {
        let dir = self.top.join(folder);
        // Notes of pages with nothing but handwriting are removed at the
        // end; until then their names stay taken.
        let mut ink_only = Vec::new();
        for series in section.page_series() {
            for page in series.pages() {
                let title = short(page.title_text().unwrap_or_default());
                let stem = reserve_note(&dir, &title)?;
                let rel = paths::join(folder, &format!("{stem}.md"));
                let mut note = NoteWriter {
                    dir: &dir,
                    stem: &stem,
                    rel: &rel,
                    report: self.report,
                    strokes: Vec::new(),
                    inline_ink: InlineInk::default(),
                    recordings: self.options.recordings,
                };
                let body = note.page(page)?;
                let strokes = std::mem::take(&mut note.strokes);
                let has_ink = !strokes.is_empty();
                // Without ink kept, the handwriting is a picture in the note.
                let picture = if has_ink && !self.options.keep_ink {
                    let svg = super::graph::sheet_svg(&sheet(strokes.clone()));
                    Some(save_attachment(
                        &dir,
                        &stem,
                        "Handwriting.svg",
                        svg.as_bytes(),
                    )?)
                } else {
                    None
                };
                let has_ink = has_ink && picture.is_none();
                if has_ink {
                    self.inks.push(InkPage {
                        folder: folder.to_owned(),
                        stem: stem.clone(),
                        sheet: sheet(strokes),
                    });
                }
                if has_ink && body.trim().is_empty() {
                    ink_only.push(stem);
                    continue;
                }
                let mut md = String::new();
                let mut fields = Vec::new();
                let created = millis(page.created_time().unix_timestamp_nanos());
                let updated = millis(page.updated_time().unix_timestamp_nanos());
                if let Some(ms) = created {
                    fields.push(("created", FrontValue::Text(crate::util::rfc3339_utc(ms))));
                }
                if let Some(ms) = updated {
                    fields.push(("updated", FrontValue::Text(crate::util::rfc3339_utc(ms))));
                }
                if let Some(author) = page.author().filter(|a| !a.trim().is_empty()) {
                    fields.push(("author", FrontValue::Text(author.to_owned())));
                }
                if !fields.is_empty() {
                    md.push_str(&front_matter(&fields));
                }
                if has_ink {
                    md.push_str(&format!("[[{stem}.ink]]\n\n"));
                }
                if let Some(rel) = &picture {
                    md.push_str(&format!("{}\n\n", embed(rel, true)));
                }
                md.push_str(body.trim_start_matches('\n'));
                if !md.ends_with('\n') {
                    md.push('\n');
                }
                write_note(&dir, &stem, &md, updated.or(created))?;
            }
        }
        for stem in ink_only {
            let path = dir.join(format!("{stem}.md"));
            fs::remove_file(&path).at(&path)?;
        }
        Ok(())
    }
}

/// True for the file name of a recording or a video.
pub(super) fn is_recording_name(name: &str) -> bool {
    let lower = name.to_lowercase();
    [
        ".m4a", ".mp3", ".wav", ".aac", ".amr", ".ogg", ".wma", ".mp4", ".mov", ".m4v", ".wmv",
        ".avi", ".3gp",
    ]
    .iter()
    .any(|e| lower.ends_with(e))
}

/// Characters of a title that name a file; OneNote takes a page's first
/// line as its title when it has none, which can be a whole paragraph.
const MAX_TITLE: usize = 100;

/// A title short enough to name a file: cut at a word before
/// [`MAX_TITLE`] characters.
pub(super) fn short(title: &str) -> String {
    let title = title.trim();
    if title.chars().count() <= MAX_TITLE {
        return title.to_owned();
    }
    let cut: String = title.chars().take(MAX_TITLE).collect();
    let at = cut
        .rfind(char::is_whitespace)
        .filter(|&i| i > MAX_TITLE / 2)
        .unwrap_or(cut.len());
    format!("{}…", cut[..at].trim_end())
}

/// Milliseconds since 1970 from nanoseconds, or `None` for a time the
/// file does not set.
fn millis(nanos: i128) -> Option<i64> {
    let ms = i64::try_from(nanos / 1_000_000).ok()?;
    // OneNote's zero time is 1601; anything before 1980 is not a real date.
    (ms > 315_532_800_000).then_some(ms)
}

/// One page as a note.
struct NoteWriter<'a> {
    /// The note's folder; its attachments go into `attachments/` there.
    dir: &'a Path,
    stem: &'a str,
    /// The note's path relative to the top, for the report.
    rel: &'a str,
    report: &'a mut ImportReport,
    /// Handwriting in pt on the page.
    strokes: Vec<Line>,
    inline_ink: InlineInk,
    /// Attached recordings and videos come along.
    recordings: bool,
}

/// A Markdown block: a paragraph, list item, table or picture.
struct Block {
    text: String,
    /// List items follow each other without a blank line.
    item: bool,
}

/// Where handwriting written in a line of text goes on the ink page: left
/// to right from the outline's corner, a new line for each paragraph.
#[derive(Default)]
struct InlineInk {
    x: f64,
    y: f64,
    left: f64,
    line_height: f64,
}

impl NoteWriter<'_> {
    fn page(&mut self, page: &Page) -> Result<String> {
        let mut contents: Vec<&PageContent> = page.contents().iter().collect();
        // Reading order: top to bottom, then left to right.
        contents.sort_by(|a, b| {
            let (ax, ay) = offsets(a);
            let (bx, by) = offsets(b);
            ay.total_cmp(&by).then(ax.total_cmp(&bx))
        });
        let mut blocks = Vec::new();
        for content in contents {
            match content {
                PageContent::Outline(outline) => {
                    let x = f64::from(outline.offset_horizontal().unwrap_or(0.0)) * HALF_INCH;
                    let y = f64::from(outline.offset_vertical().unwrap_or(0.0)) * HALF_INCH;
                    self.inline_ink = InlineInk {
                        x,
                        y,
                        left: x,
                        line_height: 0.0,
                    };
                    self.items(outline.items(), "", (x, y), &mut blocks)?;
                }
                PageContent::Image(image) => {
                    if let Some(text) = self.image(image)? {
                        blocks.push(Block { text, item: false });
                    }
                }
                PageContent::EmbeddedFile(file) => {
                    if let Some(text) = self.file(file)? {
                        blocks.push(Block { text, item: false });
                    }
                }
                PageContent::Ink(ink) => self.ink(ink, (0.0, 0.0)),
                PageContent::Unknown => {
                    self.report
                        .issue(ImportIssueKind::Unsupported, self.rel, "unknown content");
                }
            }
        }
        Ok(join(&blocks))
    }

    /// The items of an outline or of an element's children. `indent` is
    /// the indent of list items' contents; `origin` the outline's corner in
    /// pt, for handwriting.
    fn items(
        &mut self,
        items: &[OutlineItem],
        indent: &str,
        origin: (f64, f64),
        out: &mut Vec<Block>,
    ) -> Result<()> {
        let mut number = 0u32;
        for item in items {
            match item {
                OutlineItem::Group(group) => {
                    number = 0;
                    self.items(group.outlines(), indent, origin, out)?;
                }
                OutlineItem::Element(element) => {
                    self.element(element, indent, origin, &mut number, out)?;
                }
            }
        }
        Ok(())
    }

    fn element(
        &mut self,
        element: &OutlineElement,
        indent: &str,
        origin: (f64, f64),
        number: &mut u32,
        out: &mut Vec<Block>,
    ) -> Result<()> {
        let list = element.list_contents().first();
        let ordered = list.is_some_and(|l| l.list_format().contains(&'\u{fffd}'));
        let task = element.contents().iter().find_map(|c| match c {
            Content::RichText(t) => task_state(t),
            _ => None,
        });
        let marker = if let Some(done) = task {
            *number = 0;
            format!("- [{}] ", if done { "x" } else { " " })
        } else if ordered {
            *number = if *number == 0 {
                list.and_then(|l| l.list_restart())
                    .and_then(|n| u32::try_from(n).ok())
                    .filter(|n| *n > 0)
                    .unwrap_or(1)
            } else {
                *number + 1
            };
            format!("{number}. ")
        } else if list.is_some() {
            *number = 0;
            "- ".to_owned()
        } else {
            *number = 0;
            String::new()
        };
        let item = !marker.is_empty();
        let inner = format!("{indent}{}", " ".repeat(marker.chars().count()));
        let mut first = true;
        for content in element.contents() {
            let text = match content {
                Content::RichText(rt) => {
                    self.embedded_ink(rt);
                    let text = inline(rt, false);
                    let text = with_tags(text, rt);
                    if text.trim().is_empty() {
                        None
                    } else if item {
                        Some(text)
                    } else {
                        Some(format!("{}{text}", heading(rt.paragraph_style())))
                    }
                }
                Content::Table(table) => {
                    let table = self.table(table)?;
                    // A table cannot start a list item's first line.
                    if first && item {
                        out.push(Block {
                            text: format!("{indent}{}", marker.trim_end()),
                            item: true,
                        });
                        first = false;
                    }
                    out.push(Block {
                        text: indent_lines(&table, if item { &inner } else { indent }),
                        item: false,
                    });
                    continue;
                }
                Content::Image(image) => self.image(image)?,
                Content::EmbeddedFile(file) => self.file(file)?,
                Content::Ink(ink) => {
                    self.ink(ink, origin);
                    None
                }
                Content::Unknown => {
                    self.report
                        .issue(ImportIssueKind::Unsupported, self.rel, "unknown content");
                    None
                }
            };
            let Some(text) = text else { continue };
            let lead = if first && item {
                format!("{indent}{marker}")
            } else if item {
                inner.clone()
            } else {
                indent.to_owned()
            };
            first = false;
            // A soft line break continues the block on the next line.
            let cont = if item { inner.as_str() } else { indent };
            let text = text.replace('\n', &format!("\\\n{cont}"));
            out.push(Block {
                text: format!("{lead}{text}"),
                item,
            });
        }
        if item && first {
            // A list item with no text keeps its place in the list.
            out.push(Block {
                text: format!("{indent}{}", marker.trim_end()),
                item: true,
            });
        }
        let child_indent = if item { inner.as_str() } else { indent };
        self.items(element.children(), child_indent, origin, out)
    }

    fn table(&mut self, table: &Table) -> Result<String> {
        let mut rows: Vec<Vec<String>> = Vec::new();
        for row in table.contents() {
            let mut cells = Vec::new();
            for cell in row.contents() {
                let mut parts = Vec::new();
                for element in cell.contents() {
                    self.cell_element(element, &mut parts)?;
                }
                cells.push(parts.join("<br>"));
            }
            rows.push(cells);
        }
        let cols = rows.iter().map(Vec::len).max().unwrap_or(0).max(1);
        let mut out = String::new();
        for (i, row) in rows.iter().enumerate() {
            out.push('|');
            for c in 0..cols {
                let cell = row.get(c).map(String::as_str).unwrap_or("");
                out.push_str(&format!(" {cell} |"));
            }
            out.push('\n');
            if i == 0 {
                out.push('|');
                out.push_str(&" --- |".repeat(cols));
                out.push('\n');
            }
        }
        Ok(out.trim_end().to_owned())
    }

    /// The text of a table cell: everything on one line.
    fn cell_element(&mut self, element: &OutlineElement, parts: &mut Vec<String>) -> Result<()> {
        for content in element.contents() {
            let text = match content {
                Content::RichText(rt) => {
                    let text = inline(rt, true);
                    Some(with_tags(text, rt).replace('\n', "<br>"))
                }
                Content::Table(table) => {
                    // Markdown has no table in a table: its cells in a row.
                    let inner = self.table(table)?;
                    Some(
                        inner
                            .lines()
                            .filter(|l| !l.contains("| --- |"))
                            .map(|l| l.trim_matches('|').trim().replace('|', "\\|"))
                            .collect::<Vec<_>>()
                            .join("<br>"),
                    )
                }
                Content::Image(image) => self.image(image)?,
                Content::EmbeddedFile(file) => self.file(file)?,
                Content::Ink(_) | Content::Unknown => {
                    self.report.issue(
                        ImportIssueKind::Unsupported,
                        self.rel,
                        "handwriting in a table",
                    );
                    None
                }
            };
            if let Some(t) = text.filter(|t| !t.trim().is_empty()) {
                parts.push(t);
            }
        }
        for child in element.children() {
            if let OutlineItem::Element(e) = child {
                self.cell_element(e, parts)?;
            }
        }
        Ok(())
    }

    fn image(&mut self, image: &Image) -> Result<Option<String>> {
        if image.data_status() != FileDataStatus::Available {
            self.report
                .issue(ImportIssueKind::MissingAttachment, self.rel, "");
            return Ok(None);
        }
        let Some(bytes) = read_limited(image.read(), image.size()) else {
            self.report
                .issue(ImportIssueKind::MissingAttachment, self.rel, "");
            return Ok(None);
        };
        let ext = image
            .extension()
            .map(|e| e.trim_start_matches('.').to_lowercase())
            .filter(|e| !e.is_empty())
            .unwrap_or_else(|| sniff(&bytes).to_owned());
        let name = match image.image_filename().map(str::trim) {
            Some(n) if !n.is_empty() && n.contains('.') => n.to_owned(),
            Some(n) if !n.is_empty() => format!("{n}.{ext}"),
            _ => format!("image.{ext}"),
        };
        let rel = save_attachment(self.dir, self.stem, &name, &bytes)?;
        // The alt text is left out: OneNote fills it with the text it
        // recognized in the picture, which is rarely a description.
        Ok(Some(embed(&rel, is_image_name(&rel))))
    }

    fn file(&mut self, file: &EmbeddedFile) -> Result<Option<String>> {
        if file.data_status() != FileDataStatus::Available {
            self.report.issue(
                ImportIssueKind::MissingAttachment,
                self.rel,
                file.filename(),
            );
            return Ok(None);
        }
        let Some(bytes) = read_limited(Some(file.read()), Some(file.size())) else {
            self.report.issue(
                ImportIssueKind::MissingAttachment,
                self.rel,
                file.filename(),
            );
            return Ok(None);
        };
        let name = if file.filename().trim().is_empty() {
            "attachment.bin"
        } else {
            file.filename().trim()
        };
        if !self.recordings && is_recording_name(name) {
            return Ok(None);
        }
        let rel = save_attachment(self.dir, self.stem, name, &bytes)?;
        Ok(Some(embed(&rel, is_image_name(&rel))))
    }

    /// Handwriting placed on the page (or in an outline at `origin`).
    fn ink(&mut self, ink: &Ink, origin: (f64, f64)) {
        let at = (
            origin.0 + f64::from(ink.offset_horizontal().unwrap_or(0.0)) * HALF_INCH,
            origin.1 + f64::from(ink.offset_vertical().unwrap_or(0.0)) * HALF_INCH,
        );
        for stroke in ink.ink_strokes() {
            if let Some(line) = line(stroke, at) {
                self.strokes.push(line);
            }
        }
        for group in ink.child_groups() {
            self.ink(group, at);
        }
    }

    /// Handwriting written into a line of text: OneNote lays it out with
    /// the words, which Markdown cannot do, so it goes onto the ink page
    /// word by word from the outline's corner.
    fn embedded_ink(&mut self, rt: &RichText) {
        let objects = rt.embedded_objects();
        if objects.is_empty() {
            return;
        }
        const GAP: f64 = 6.0;
        for object in objects {
            match object {
                EmbeddedObject::Ink(container) => {
                    let mut lines = Vec::new();
                    collect(container.ink(), (0.0, 0.0), &mut lines);
                    let (min_x, min_y, max_x, max_y) = bounds(&lines);
                    if !min_x.is_finite() {
                        continue;
                    }
                    let shift = (self.inline_ink.x - min_x, self.inline_ink.y - min_y);
                    for mut line in lines {
                        for d in &mut line.points {
                            d.x += shift.0;
                            d.y += shift.1;
                        }
                        self.strokes.push(line);
                    }
                    self.inline_ink.x += max_x - min_x + GAP;
                    self.inline_ink.line_height = self.inline_ink.line_height.max(max_y - min_y);
                }
                EmbeddedObject::InkSpace(_) => self.inline_ink.x += GAP * 2.0,
                EmbeddedObject::InkLineBreak => self.new_ink_line(),
            }
        }
        self.new_ink_line();
    }

    fn new_ink_line(&mut self) {
        let ink = &mut self.inline_ink;
        if ink.line_height > 0.0 {
            ink.y += ink.line_height + 8.0;
        }
        ink.x = ink.left;
        ink.line_height = 0.0;
    }
}

/// Strokes of an ink object and its groups, relative to `at`.
fn collect(ink: &Ink, at: (f64, f64), out: &mut Vec<Line>) {
    let at = (
        at.0 + f64::from(ink.offset_horizontal().unwrap_or(0.0)) * HALF_INCH,
        at.1 + f64::from(ink.offset_vertical().unwrap_or(0.0)) * HALF_INCH,
    );
    for stroke in ink.ink_strokes() {
        if let Some(line) = line(stroke, at) {
            out.push(line);
        }
    }
    for group in ink.child_groups() {
        collect(group, at, out);
    }
}

/// A OneNote stroke as an Inkstead stroke, at `at` (pt) on the page.
fn line(stroke: &onenote_parser::contents::InkStroke, at: (f64, f64)) -> Option<Line> {
    let points: Vec<Dot> = stroke
        .absolute_path()
        .iter()
        .map(|p| {
            Dot::new(
                at.0 + f64::from(p.x()) * INK_UNIT,
                at.1 + f64::from(p.y()) * INK_UNIT,
            )
        })
        .filter(|d| d.x.is_finite() && d.y.is_finite())
        .collect();
    if points.is_empty() {
        return None;
    }
    // A COLORREF: red in the low byte.
    let c = stroke.color().unwrap_or(0);
    let rgba = [c as u8, (c >> 8) as u8, (c >> 16) as u8, 255];
    // OneNote draws a highlighter translucent.
    let highlighter = stroke.transparency().is_some_and(|t| t < 255);
    let width = f64::from(stroke.width().max(stroke.height())) * INK_UNIT;
    Some(Line {
        tool: if highlighter {
            Tool::Highlighter
        } else {
            Tool::Ballpoint
        },
        rgba,
        width: if width.is_finite() && width > 0.0 {
            width.clamp(0.2, 72.0)
        } else {
            1.0
        },
        points,
    })
}

fn bounds(lines: &[Line]) -> (f64, f64, f64, f64) {
    let mut b = (
        f64::INFINITY,
        f64::INFINITY,
        f64::NEG_INFINITY,
        f64::NEG_INFINITY,
    );
    for d in lines.iter().flat_map(|l| &l.points) {
        b = (b.0.min(d.x), b.1.min(d.y), b.2.max(d.x), b.3.max(d.y));
    }
    b
}

/// One ink page that holds all strokes: at least A4, larger when the
/// handwriting reaches further. The text of the page is not on it, so the
/// handwriting moves up to start at the top margin (in OneNote it often
/// stands below the text); strokes left of the page move onto it. The
/// strokes keep their places to each other.
pub(super) fn ink_sheet(strokes: Vec<Line>) -> Sheet {
    sheet(strokes)
}

fn sheet(mut strokes: Vec<Line>) -> Sheet {
    let (min_x, min_y, _, _) = bounds(&strokes);
    let shift = (
        if min_x < 0.0 {
            PAGE_MARGIN - min_x
        } else {
            0.0
        },
        if min_y.is_finite() {
            PAGE_MARGIN - min_y
        } else {
            0.0
        },
    );
    if shift != (0.0, 0.0) {
        for d in strokes.iter_mut().flat_map(|l| &mut l.points) {
            d.x += shift.0;
            d.y += shift.1;
        }
    }
    let (_, _, max_x, max_y) = bounds(&strokes);
    Sheet {
        width: PAGE_MIN.0.max((max_x + PAGE_MARGIN).ceil()),
        height: PAGE_MIN.1.max((max_y + PAGE_MARGIN).ceil()),
        strokes,
        ..Sheet::default()
    }
}

fn offsets(content: &PageContent) -> (f32, f32) {
    let (x, y) = match content {
        PageContent::Outline(o) => (o.offset_horizontal(), o.offset_vertical()),
        PageContent::Image(i) => (i.offset_horizontal(), i.offset_vertical()),
        PageContent::EmbeddedFile(f) => (f.offset_horizontal(), f.offset_vertical()),
        PageContent::Ink(i) => (i.offset_horizontal(), i.offset_vertical()),
        PageContent::Unknown => (None, None),
    };
    (x.unwrap_or(0.0), y.unwrap_or(0.0))
}

/// Paragraphs apart by a blank line, list items on consecutive lines.
fn join(blocks: &[Block]) -> String {
    let mut out = String::new();
    for (i, b) in blocks.iter().enumerate() {
        if i > 0 {
            let tight = b.item && blocks[i - 1].item;
            out.push_str(if tight { "\n" } else { "\n\n" });
        }
        out.push_str(&b.text);
    }
    if !out.is_empty() {
        out.push('\n');
    }
    out
}

fn indent_lines(text: &str, indent: &str) -> String {
    text.lines()
        .map(|l| format!("{indent}{l}"))
        .collect::<Vec<_>>()
        .join("\n")
}

/// `## ` for a paragraph in OneNote's Heading 2 style, and so on.
fn heading(style: &ParagraphStyling) -> String {
    let level = match style.style_id() {
        Some("h1") => 1,
        Some("h2") => 2,
        Some("h3") => 3,
        Some("h4") => 4,
        Some("h5") => 5,
        Some("h6") => 6,
        _ => return String::new(),
    };
    format!("{} ", "#".repeat(level))
}

/// `Some(done)` when the paragraph carries a To Do tag (a check box).
fn task_state(rt: &RichText) -> Option<bool> {
    rt.note_tags().iter().find_map(|tag| {
        let check_box = tag
            .definition()
            .is_some_and(|d| format!("{:?}", d.shape()).contains("CheckBox"));
        (check_box || tag.item_status().task_tag()).then(|| tag.item_status().completed())
    })
}

/// The paragraph followed by its tags other than To Do, as `#tags`.
fn with_tags(text: String, rt: &RichText) -> String {
    let tags: BTreeSet<String> = rt
        .note_tags()
        .iter()
        .filter_map(|tag| {
            let def = tag.definition()?;
            if format!("{:?}", def.shape()).contains("CheckBox") || tag.item_status().task_tag() {
                return None;
            }
            tag_name(def.label())
        })
        .collect();
    if tags.is_empty() || text.trim().is_empty() {
        return text;
    }
    let tags: Vec<String> = tags.into_iter().map(|t| format!("#{t}")).collect();
    format!("{text} {}", tags.join(" "))
}

/// The text of a paragraph as Markdown, with bold, italic, struck out and
/// highlighted runs and links. Soft line breaks are `\n`. An equation is
/// its text, in the Unicode math letters OneNote stores.
fn inline(rt: &RichText, cell: bool) -> String {
    let units: Vec<u16> = rt.text().encode_utf16().collect();
    let total = units.len() as u32;
    let fallback = [rt.paragraph_style().clone()];
    let styles = if rt.text_run_formatting().is_empty() {
        &fallback[..]
    } else {
        rt.text_run_formatting()
    };
    // Runs as in [MS-ONE] 2.2.23: run i ends at TextRunIndex[i], the last
    // at the end of the text.
    let mut runs = Vec::new();
    let mut start = 0u32;
    for (i, style) in styles.iter().enumerate() {
        let end = rt
            .text_run_indices()
            .get(i)
            .copied()
            .unwrap_or(total)
            .min(total)
            .max(start);
        runs.push((start, end, style));
        start = end;
    }
    let links = rt.hyperlinks();

    // Pieces with one style and one link each.
    let mut cuts: Vec<u32> = runs.iter().flat_map(|r| [r.0, r.1]).collect();
    cuts.extend(links.iter().flat_map(|l| [l.start(), l.end()]));
    cuts.sort_unstable();
    cuts.dedup();
    let mut pieces: Vec<(String, &ParagraphStyling, Option<usize>)> = Vec::new();
    for w in cuts.windows(2) {
        let (a, b) = (w[0], w[1]);
        let Some(&(_, _, style)) = runs.iter().find(|r| r.0 <= a && a < r.1) else {
            continue;
        };
        if style.hidden() {
            continue;
        }
        let text = String::from_utf16_lossy(&units[a as usize..(b as usize).min(units.len())]);
        let text: String = text
            .chars()
            .map(|c| if c == '\u{b}' { '\n' } else { c })
            .filter(|c| *c != '\r' && *c != '\u{fddf}')
            .collect();
        let link = links.iter().position(|l| l.start() <= a && a < l.end());
        pieces.push((text, style, link));
    }

    let mut out = String::new();
    let mut i = 0;
    while i < pieces.len() {
        let link = pieces[i].2;
        let mut j = i;
        let mut inner = String::new();
        while j < pieces.len() && pieces[j].2 == link {
            let (text, style, _) = &pieces[j];
            let line_start = out.is_empty() && inner.is_empty();
            inner.push_str(&styled(text, style, line_start, cell));
            j += 1;
        }
        match link {
            Some(l) if !inner.trim().is_empty() => {
                let target = links[l].target();
                out.push_str(&format!("[{inner}]({})", destination(target)));
            }
            _ => out.push_str(&inner),
        }
        i = j;
    }
    out
}

/// A piece of text with its style as Markdown. White space at its edges
/// stays outside the markers, which Markdown needs.
fn styled(text: &str, style: &ParagraphStyling, line_start: bool, cell: bool) -> String {
    let core = text.trim_matches(|c: char| c == ' ' || c == '\n' || c == '\t');
    if core.is_empty() {
        return text.to_owned();
    }
    let lead = &text[..text.len() - text.trim_start_matches([' ', '\n', '\t']).len()];
    let trail = &text[text.trim_end_matches([' ', '\n', '\t']).len()..];
    let mut body = escape_text(core, line_start && lead.is_empty(), cell);
    let mut marks = Vec::new();
    if style.bold() {
        marks.push("**");
    }
    if style.italic() {
        marks.push("*");
    }
    if style.strikethrough() {
        marks.push("~~");
    }
    if style.highlight().is_some() {
        marks.push("==");
    }
    for m in &marks {
        body = format!("{m}{body}");
    }
    for m in marks.iter().rev() {
        body.push_str(m);
    }
    format!("{lead}{body}{trail}")
}

/// Escapes text word by word, so that Markdown shows it as written.
fn escape_text(text: &str, line_start: bool, cell: bool) -> String {
    let mut out = String::with_capacity(text.len() + 4);
    let mut word = String::new();
    let mut first = true;
    let mut at_line_start = line_start;
    for c in text.chars() {
        if c == ' ' || c == '\n' || c == '\t' {
            if !word.is_empty() {
                out.push_str(&super::html::escape(&word, first && at_line_start, cell));
                word.clear();
                first = false;
            }
            out.push(c);
            if c == '\n' {
                first = true;
                at_line_start = true;
            }
        } else {
            word.push(c);
        }
    }
    if !word.is_empty() {
        out.push_str(&super::html::escape(&word, first && at_line_start, cell));
    }
    out
}

/// Reads an attachment up to [`MAX_ATTACHMENT`].
fn read_limited(reader: Option<Box<dyn std::io::Read>>, size: Option<u64>) -> Option<Vec<u8>> {
    let mut reader = reader?;
    if size.is_some_and(|s| s > MAX_ATTACHMENT) {
        return None;
    }
    let mut bytes = Vec::new();
    reader
        .by_ref()
        .take(MAX_ATTACHMENT)
        .read_to_end(&mut bytes)
        .ok()?;
    Some(bytes)
}

/// The extension of a picture without a name, from its first bytes.
fn sniff(bytes: &[u8]) -> &'static str {
    match bytes {
        [0x89, b'P', b'N', b'G', ..] => "png",
        [0xFF, 0xD8, 0xFF, ..] => "jpg",
        [b'G', b'I', b'F', b'8', ..] => "gif",
        [b'B', b'M', ..] => "bmp",
        [b'I', b'I', 42, 0, ..] | [b'M', b'M', 0, 42, ..] => "tiff",
        [
            b'R',
            b'I',
            b'F',
            b'F',
            _,
            _,
            _,
            _,
            b'W',
            b'E',
            b'B',
            b'P',
            ..,
        ] => "webp",
        [1, 0, 0, 0, ..] => "emf",
        [0xD7, 0xCD, 0xC6, 0x9A, ..] => "wmf",
        _ => "bin",
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn long_titles_are_cut_at_a_word() {
        assert_eq!(short("  Biologie "), "Biologie");
        let long = "word ".repeat(40);
        let cut = short(&long);
        assert!(cut.ends_with("word…"), "{cut}");
        assert!(cut.chars().count() <= MAX_TITLE + 1);
        let one = "x".repeat(300);
        assert_eq!(short(&one).chars().count(), MAX_TITLE + 1);
    }

    #[test]
    fn sniffs_pictures() {
        assert_eq!(sniff(b"\x89PNG\r\n"), "png");
        assert_eq!(sniff(&[0xFF, 0xD8, 0xFF, 0xE0]), "jpg");
        assert_eq!(sniff(b"GIF89a"), "gif");
        assert_eq!(sniff(b"RIFF\0\0\0\0WEBP"), "webp");
        assert_eq!(sniff(b"xyz"), "bin");
    }

    #[test]
    fn a_sheet_holds_every_stroke() {
        let line = |pts: &[(f64, f64)]| Line {
            tool: Tool::Ballpoint,
            rgba: [0, 0, 0, 255],
            width: 1.0,
            points: pts.iter().map(|&(x, y)| Dot::new(x, y)).collect(),
        };
        // Handwriting low on the OneNote page moves up to the margin.
        let s = sheet(vec![
            line(&[(10.0, 500.0), (100.0, 1500.0)]),
            line(&[(50.0, 600.0)]),
        ]);
        assert_eq!(s.strokes[0].points[0].y, PAGE_MARGIN);
        assert_eq!(s.strokes[1].points[0].y, PAGE_MARGIN + 100.0);
        assert_eq!(s.strokes[0].points[0].x, 10.0);
        assert_eq!((s.width, s.height), (595.0, 1072.0));
        let s = sheet(vec![line(&[(-20.0, 5.0), (900.0, 50.0)])]);
        assert_eq!(s.strokes[0].points[0].x, PAGE_MARGIN);
        assert!(s.width >= 900.0 + 20.0 + PAGE_MARGIN);
    }

    #[test]
    fn failed_sections_are_named() {
        let root = Path::new("/tmp/x/pkg");
        assert_eq!(
            failed_section(
                "failed to import section /tmp/x/pkg/Group/Biology.one: Unexpected end of file",
                root
            ),
            Some((
                "Group/Biology".to_owned(),
                "Unexpected end of file".to_owned()
            ))
        );
        assert_eq!(failed_section("unknown property 0x1234", root), None);
    }

    #[test]
    fn text_is_escaped_word_by_word() {
        assert_eq!(
            escape_text("# not a heading", true, false),
            "\\# not a heading"
        );
        assert_eq!(escape_text("a *b* c", false, false), "a \\*b\\* c");
        assert_eq!(escape_text("x | y", false, true), "x \\| y");
    }
}
