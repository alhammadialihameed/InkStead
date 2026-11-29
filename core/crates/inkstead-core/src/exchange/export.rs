// SPDX-License-Identifier: GPL-3.0-or-later

//! Export (SYN-21): new files in a folder the app chose, never in the
//! library. Notebooks reuse the vector PDF of PEN-20 and the page SVG;
//! notes go through the core's text PDF, so the result is the same on
//! every platform.

use std::collections::HashMap;
use std::fs;
use std::io::{self, Write as _};
use std::path::{Path, PathBuf};

use comrak::Arena;
use comrak::nodes::{AstNode, NodeValue};

use super::{EXPORT_MARKER, EXPORT_README};
use crate::doc::notebook::Notebook;
use crate::document::web::{Block, BlockKind};
use crate::error::{Error, IoContext, Result};
use crate::ids::NotebookId;
use crate::library::{INKSTEAD_DIR, Library};
use crate::markdown::links::{LinkKind, extract, has_scheme};
use crate::paths;
use crate::relink::encode_destination;
use crate::resolve::Resolver;
use crate::tree::ItemKind;
use crate::util::{safe_file_stem, unique_name};

/// Folder in a Markdown export that holds the pictures.
const ASSETS: &str = "assets";

/// Files of a Markdown export: name in the archive and content.
type Assets = Vec<(String, Vec<u8>)>;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ExportFormat {
    /// A notebook (vector) or a note (text).
    Pdf,
    /// One picture per notebook page.
    Png,
    /// A note with its attachments, or a notebook with one picture per
    /// page. A single `.md` when nothing is attached, else a `.zip`.
    Markdown,
    /// A folder or the whole library, folders kept.
    Zip,
}

#[derive(Clone, Debug)]
pub struct ExportOptions {
    /// Resolution of PNG pages and of the page pictures in Markdown.
    pub dpi: u32,
    /// For `.zip` of the whole library: include `.inkstead/crdt/`, the
    /// full history of every document.
    pub with_history: bool,
    /// For a `.zip` (a folder or the whole library): a passphrase writes it
    /// as `.zip.age` instead, encrypted with age's scrypt passphrase recipient
    /// (spec 08 SYN-21). The zip is streamed through the encryption, so none
    /// of it is on disk unencrypted. Empty or `None`: a plain `.zip`.
    pub passphrase: Option<String>,
}

impl Default for ExportOptions {
    fn default() -> Self {
        ExportOptions {
            dpi: 300,
            with_history: false,
            passphrase: None,
        }
    }
}

/// The age encryptor for an export passphrase.
fn passphrase_encryptor(passphrase: &str) -> age::Encryptor {
    age::Encryptor::with_user_passphrase(age::secrecy::SecretString::from(passphrase.to_owned()))
}

/// Decrypts an encrypted export (`.zip.age`) with its passphrase into `dest`
/// (a `.zip`), for the import of such an archive. A wrong passphrase is an
/// `InvalidArgument` and leaves nothing at `dest`.
pub fn decrypt_export(src: &Path, passphrase: &str, dest: &Path) -> Result<()> {
    let wrong = |e: &dyn std::fmt::Display| Error::InvalidArgument(format!("age: {e}"));
    let file = fs::File::open(src).at(src)?;
    let decryptor = age::Decryptor::new(io::BufReader::new(file)).map_err(|e| wrong(&e))?;
    let identity =
        age::scrypt::Identity::new(age::secrecy::SecretString::from(passphrase.to_owned()));
    let mut reader = decryptor
        .decrypt(std::iter::once(&identity as &dyn age::Identity))
        .map_err(|e| wrong(&e))?;
    let tmp = dest.with_extension("zip.inkstead-tmp");
    let result = (|| {
        let mut out = fs::File::create(&tmp).at(&tmp)?;
        io::copy(&mut reader, &mut out).map_err(|e| wrong(&e))?;
        out.sync_all().at(&tmp)
    })();
    match result {
        Ok(()) => fs::rename(&tmp, dest).at(dest),
        Err(e) => {
            let _ = fs::remove_file(&tmp);
            Err(e)
        }
    }
}

/// What an item of this kind can be exported as, in menu order.
pub fn export_formats(kind: ItemKind) -> Vec<ExportFormat> {
    match kind {
        ItemKind::Notebook => vec![ExportFormat::Pdf, ExportFormat::Png, ExportFormat::Markdown],
        ItemKind::Note => vec![ExportFormat::Pdf, ExportFormat::Markdown],
        ItemKind::Folder => vec![ExportFormat::Zip],
        _ => Vec::new(),
    }
}

/// Files of the zip being written, with their name in the archive.
struct ZipOut<W: io::Write + io::Seek> {
    zip: zip::ZipWriter<W>,
    path: PathBuf,
}

fn zip_err(e: zip::result::ZipError) -> Error {
    Error::InvalidArgument(format!("zip: {e}"))
}

/// The age stream an encrypted export is written through.
type AgeOut = zip::write::StreamWriter<age::stream::StreamWriter<io::BufWriter<fs::File>>>;

impl ZipOut<fs::File> {
    fn create(path: &Path) -> Result<ZipOut<fs::File>> {
        let file = fs::File::create(path).at(path)?;
        Ok(ZipOut {
            zip: zip::ZipWriter::new(file),
            path: path.to_owned(),
        })
    }
}

impl ZipOut<AgeOut> {
    /// A zip streamed through age encryption with `passphrase` into `path`.
    fn encrypted(path: &Path, passphrase: &str) -> Result<ZipOut<AgeOut>> {
        let file = fs::File::create(path).at(path)?;
        let writer = passphrase_encryptor(passphrase)
            .wrap_output(io::BufWriter::new(file))
            .at(path)?;
        Ok(ZipOut {
            zip: zip::ZipWriter::new_stream(writer),
            path: path.to_owned(),
        })
    }

    /// Ends the zip, then the age stream (its last chunk).
    fn finish_encrypted(self) -> Result<()> {
        let path = self.path.clone();
        let stream = self.zip.finish().map_err(zip_err)?.into_inner();
        let mut buffered = stream.finish().at(&path)?;
        buffered.flush().at(&path)
    }
}

impl<W: io::Write + io::Seek> ZipOut<W> {
    fn options(size: u64) -> zip::write::SimpleFileOptions {
        zip::write::SimpleFileOptions::default()
            .compression_method(zip::CompressionMethod::Deflated)
            .large_file(size >= u64::from(u32::MAX))
    }

    fn bytes(&mut self, name: &str, bytes: &[u8]) -> Result<()> {
        self.zip
            .start_file(name, Self::options(bytes.len() as u64))
            .map_err(zip_err)?;
        self.zip.write_all(bytes).at(&self.path)
    }

    /// Streams a file into the archive, so a large one is never read
    /// into memory.
    fn file(&mut self, name: &str, source: &Path) -> Result<()> {
        let meta = fs::metadata(source).at(source)?;
        let mut options = Self::options(meta.len());
        if let Ok(modified) = meta.modified()
            && let Some(dt) = zip_time(modified)
        {
            options = options.last_modified_time(dt);
        }
        self.zip.start_file(name, options).map_err(zip_err)?;
        let mut input = fs::File::open(source).at(source)?;
        io::copy(&mut input, &mut self.zip).at(source)?;
        Ok(())
    }

    fn dir(&mut self, name: &str) -> Result<()> {
        self.zip
            .add_directory(name, Self::options(0))
            .map_err(zip_err)
    }

    fn finish(self) -> Result<()> {
        self.zip.finish().map_err(zip_err)?;
        Ok(())
    }
}

/// A file time as the local calendar time zip stores.
fn zip_time(t: std::time::SystemTime) -> Option<zip::DateTime> {
    use chrono::{Datelike, Timelike};
    let t = chrono::DateTime::<chrono::Local>::from(t).naive_local();
    zip::DateTime::from_date_and_time(
        u16::try_from(t.year()).ok()?,
        t.month() as u8,
        t.day() as u8,
        t.hour() as u8,
        t.minute() as u8,
        t.second() as u8,
    )
    .ok()
}

const README: &str = "This archive was exported from Inkstead.

Notes are Markdown files (.md) and open in any text editor or in Obsidian.
A handwritten notebook is a folder Name.ink/: book.json lists its pages in
order, each page is a .inkj file (open JSON, described at
https://github.com/alhammadialihameed/inkstead/blob/main/docs/formats/ink-format.md)
with an .svg picture of the page next to it. PDFs, pictures and other files
are kept as they were. Highlights and notes on a PDF are in Name.pdf.md.

To bring the archive back into Inkstead, choose Import in the library and
pick this file.
";

impl Library {
    /// Exports the item at `path` (`""` for the whole library) into the
    /// folder `dest_dir` and returns the files written there. A taken name
    /// in `dest_dir` gets " (2)".
    pub fn export_item(
        &self,
        path: &str,
        format: ExportFormat,
        dest_dir: &Path,
        options: &ExportOptions,
    ) -> Result<Vec<PathBuf>> {
        let rel = paths::normalize(path)?;
        fs::create_dir_all(dest_dir).at(dest_dir)?;
        let kind = if rel.is_empty() {
            ItemKind::Folder
        } else {
            self.item(&rel)?.kind
        };
        if !export_formats(kind).contains(&format) {
            return Err(Error::InvalidArgument(format!(
                "a {} cannot be exported as {format:?}",
                kind.as_str()
            )));
        }
        let dpi = options.dpi.clamp(36, 1200);
        match (kind, format) {
            (ItemKind::Notebook, f) => {
                let book = self.notebook_at(&rel)?;
                let book = book.lock().unwrap_or_else(|e| e.into_inner());
                book.save()?;
                let stem = safe_file_stem(&book.title());
                match f {
                    ExportFormat::Pdf => {
                        let dest = dest_dir.join(unique_name(dest_dir, &stem, ".pdf")?);
                        book.export_pdf(&dest, &Default::default())?;
                        Ok(vec![dest])
                    }
                    ExportFormat::Png => {
                        let pages = page_pngs(&book, dpi)?;
                        let mut out = Vec::new();
                        let width = digits(pages.len());
                        for (i, png) in pages.iter().enumerate() {
                            let name = format!("{stem} {:0width$}", i + 1);
                            let dest = dest_dir.join(unique_name(dest_dir, &name, ".png")?);
                            crate::util::write_atomic(&dest, png)?;
                            out.push(dest);
                        }
                        Ok(out)
                    }
                    _ => {
                        let pages = page_pngs(&book, dpi)?;
                        let width = digits(pages.len());
                        let mut md = format!("# {}\n", book.title().trim());
                        let mut files = Vec::new();
                        for (i, png) in pages.into_iter().enumerate() {
                            let name = format!("{ASSETS}/page-{:0width$}.png", i + 1);
                            md.push_str(&format!("\n![Page {}]({name})\n", i + 1));
                            files.push((name, png));
                        }
                        Ok(vec![write_markdown(dest_dir, &stem, &md, &files)?])
                    }
                }
            }
            (ItemKind::Note, ExportFormat::Pdf) => {
                let note = self.note_at(&rel)?;
                let title = note.title();
                let dest = dest_dir.join(unique_name(dest_dir, &safe_file_stem(&title), ".pdf")?);
                let bytes = crate::pdf::text_pdf(&title, &pdf_blocks(&note.text(), &title))?;
                crate::util::write_atomic(&dest, &bytes)?;
                Ok(vec![dest])
            }
            (ItemKind::Note, _) => {
                let note = self.note_at(&rel)?;
                let (md, files) = self.portable_markdown(&rel, &note.text(), dpi)?;
                let stem = safe_file_stem(&note.title());
                Ok(vec![write_markdown(dest_dir, &stem, &md, &files)?])
            }
            _ => Ok(vec![self.export_zip(&rel, dest_dir, options)?]),
        }
    }

    pub(crate) fn notebook_at(
        &self,
        rel: &str,
    ) -> Result<std::sync::Arc<std::sync::Mutex<Notebook>>> {
        let id = self
            .item(rel)?
            .notebook_id
            .ok_or_else(|| Error::NotFound(format!("notebook {rel}")))?;
        let id = NotebookId::parse(&id).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        self.open_notebook_shared(&id)
    }

    fn note_at(&self, rel: &str) -> Result<std::sync::Arc<crate::Note>> {
        self.load_note(rel)?
            .ok_or_else(|| Error::NotFound(format!("note {rel}")))
    }

    /// The note's text with every attached file and handwriting block
    /// pointing into `assets/`, and those files. Wikilink embeds become
    /// Markdown images, so any Markdown reader shows them; links to other
    /// notes stay as they are.
    fn portable_markdown(&self, rel: &str, text: &str, dpi: u32) -> Result<(String, Assets)> {
        let resolver = Resolver::new(self.walk("")?.into_iter().map(|s| s.path));
        let mut files: Assets = Vec::new();
        let mut taken: HashMap<String, String> = HashMap::new();
        let mut edits: Vec<(std::ops::Range<usize>, String)> = Vec::new();
        for link in extract(text).links {
            let Some(range) = link.target_range.clone() else {
                continue;
            };
            if has_scheme(&link.target) {
                continue;
            }
            let Some(item) = resolver.resolve(&link.target, rel) else {
                continue;
            };
            let abs = paths::fs_path(self.root(), &item);
            if item.to_lowercase().ends_with(".md") || !abs.is_file() {
                continue;
            }
            let asset = match taken.get(&item) {
                Some(a) => a.clone(),
                None => {
                    let (name, bytes) = asset_of(&item, &abs, dpi)?;
                    let name = unique_asset(&files, &name);
                    files.push((name.clone(), bytes));
                    taken.insert(item.clone(), name.clone());
                    name
                }
            };
            let dest = encode_destination(&asset);
            match link.kind {
                LinkKind::Markdown => edits.push((range, dest)),
                LinkKind::Wiki => {
                    let open = if link.embed { "![[" } else { "[[" };
                    let Some(start) = range.start.checked_sub(open.len()) else {
                        continue;
                    };
                    if text.get(start..range.start) != Some(open) {
                        continue;
                    }
                    let Some(close) = text[range.end..].find("]]") else {
                        continue;
                    };
                    let inner = &text[range.end..range.end + close];
                    let alias = inner.split_once('|').map(|(_, a)| a.trim()).filter(|a| {
                        !a.is_empty() && !a.chars().all(|c| c.is_ascii_digit() || c == 'x')
                    });
                    let label = alias
                        .unwrap_or_else(|| paths::name(&item))
                        .replace(['[', ']'], "");
                    let bang = if link.embed { "!" } else { "" };
                    edits.push((
                        start..range.end + close + 2,
                        format!("{bang}[{label}]({dest})"),
                    ));
                }
            }
        }
        let mut out = text.to_owned();
        edits.sort_by_key(|e| std::cmp::Reverse(e.0.start));
        for (range, new) in edits {
            out.replace_range(range, &new);
        }
        Ok((out, files))
    }

    /// A folder (or the library for `""`) as `<name>.zip`, with every
    /// readable file under one top folder.
    fn export_zip(&self, rel: &str, dest_dir: &Path, options: &ExportOptions) -> Result<PathBuf> {
        // Edits still in memory go to disk first.
        for (path, note) in self.open_notes() {
            if paths::is_within(&path, rel) || rel.is_empty() {
                note.save()?;
            }
        }
        for book in self.open_notebooks() {
            book.lock().unwrap_or_else(|e| e.into_inner()).save()?;
        }
        let top = if rel.is_empty() {
            safe_file_stem(self.name())
        } else {
            safe_file_stem(paths::name(rel))
        };
        // A whole library is named like a backup (SYN-19): "Inkstead <name> <date>".
        let file_stem = if rel.is_empty() {
            format!("Inkstead {top} {}", chrono::Local::now().format("%Y-%m-%d"))
        } else {
            top.clone()
        };
        let passphrase = options.passphrase.as_deref().filter(|p| !p.is_empty());
        let ext = if passphrase.is_some() {
            ".zip.age"
        } else {
            ".zip"
        };
        let dest = dest_dir.join(unique_name(dest_dir, &file_stem, ext)?);
        let tmp = dest.with_extension("inkstead-tmp");
        let marker = serde_json::json!({
            "format": "inkstead-export",
            "version": 1,
            "library": self.name(),
            "root": top,
            "history": rel.is_empty() && options.with_history,
        });
        let source = paths::fs_path(self.root(), rel);
        let result = match passphrase {
            None => (|| {
                let mut zip = ZipOut::create(&tmp)?;
                zip.bytes(EXPORT_MARKER, marker.to_string().as_bytes())?;
                zip.bytes(EXPORT_README, README.as_bytes())?;
                zip.dir(&format!("{top}/"))?;
                self.zip_tree(
                    &mut zip,
                    &source,
                    &top,
                    rel.is_empty(),
                    options.with_history,
                )?;
                zip.finish()
            })(),
            Some(passphrase) => (|| {
                let mut zip = ZipOut::encrypted(&tmp, passphrase)?;
                zip.bytes(EXPORT_MARKER, marker.to_string().as_bytes())?;
                zip.bytes(EXPORT_README, README.as_bytes())?;
                zip.dir(&format!("{top}/"))?;
                self.zip_tree(
                    &mut zip,
                    &source,
                    &top,
                    rel.is_empty(),
                    options.with_history,
                )?;
                zip.finish_encrypted()
            })(),
        };
        match result {
            Ok(()) => {
                fs::rename(&tmp, &dest).at(&dest)?;
                Ok(dest)
            }
            Err(e) => {
                let _ = fs::remove_file(&tmp);
                Err(e)
            }
        }
    }

    fn zip_tree(
        &self,
        zip: &mut ZipOut<impl io::Write + io::Seek>,
        dir: &Path,
        prefix: &str,
        library_root: bool,
        with_history: bool,
    ) -> Result<()> {
        let mut entries: Vec<_> = fs::read_dir(dir).at(dir)?.filter_map(|e| e.ok()).collect();
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let name = crate::text::nfc(&entry.file_name().to_string_lossy());
            let Ok(ft) = entry.file_type() else { continue };
            if ft.is_symlink() || skipped_name(&name) {
                continue;
            }
            let inner = format!("{prefix}/{name}");
            if library_root && name == INKSTEAD_DIR {
                let crdt = entry.path().join(crate::library::CRDT_DIR);
                if with_history && crdt.is_dir() {
                    let at = format!("{inner}/{}", crate::library::CRDT_DIR);
                    zip.dir(&format!("{at}/"))?;
                    self.zip_tree(zip, &crdt, &at, false, false)?;
                }
                continue;
            }
            if ft.is_dir() {
                zip.dir(&format!("{inner}/"))?;
                self.zip_tree(zip, &entry.path(), &inner, false, false)?;
            } else if ft.is_file() {
                zip.file(&inner, &entry.path())?;
            }
        }
        Ok(())
    }
}

/// Names that never go into an export or come in with an import.
pub(super) fn skipped_name(name: &str) -> bool {
    matches!(name, ".DS_Store" | "Thumbs.db" | "desktop.ini" | "__MACOSX")
        || name.ends_with(".inkstead-tmp")
}

fn digits(n: usize) -> usize {
    n.max(1).to_string().len().max(2)
}

/// Every page of a notebook as PNG, template included.
fn page_pngs(book: &Notebook, dpi: u32) -> Result<Vec<Vec<u8>>> {
    // The page SVG is in pt; resvg takes pt as 4/3 px, at 96 px per inch.
    let scale = dpi as f32 / 96.0;
    let dir = book.dir();
    let mut out = Vec::new();
    for page in book.page_summaries() {
        let svg = book.page_svg(&page.id)?;
        let png = crate::render::svg_to_png_in(&svg, scale, Some(&dir));
        if png.is_empty() {
            return Err(Error::InvalidArgument(format!(
                "page {} is too large for a PNG at {dpi} dpi",
                page.index + 1
            )));
        }
        out.push(png);
    }
    Ok(out)
}

/// The file a link points at, as it goes into `assets/`: a handwriting
/// block (an SVG with an `.inkj` next to it) as a PNG, anything else as it
/// is.
fn asset_of(item: &str, abs: &Path, dpi: u32) -> Result<(String, Vec<u8>)> {
    let name = paths::name(item);
    let (stem, ext) = paths::split_ext(name);
    if ext.is_some_and(|e| e.eq_ignore_ascii_case("svg")) && abs.with_extension("inkj").is_file() {
        let svg = fs::read_to_string(abs).at(abs)?;
        let png = crate::render::svg_to_png_in(&svg, dpi as f32 / 96.0, abs.parent());
        if !png.is_empty() {
            return Ok((format!("{ASSETS}/{stem}.png"), png));
        }
    }
    Ok((format!("{ASSETS}/{name}"), fs::read(abs).at(abs)?))
}

fn unique_asset(files: &[(String, Vec<u8>)], name: &str) -> String {
    let taken = |n: &str| files.iter().any(|(f, _)| f.eq_ignore_ascii_case(n));
    if !taken(name) {
        return name.to_owned();
    }
    let (stem, ext) = paths::split_ext(name);
    let suffix = ext.map(|e| format!(".{e}")).unwrap_or_default();
    (2..)
        .map(|n| format!("{stem} ({n}){suffix}"))
        .find(|n| !taken(n))
        .unwrap_or_else(|| name.to_owned())
}

/// `<stem>.md` when there is nothing to attach, else `<stem>.zip` with the
/// note and its `assets/` folder.
fn write_markdown(
    dest_dir: &Path,
    stem: &str,
    md: &str,
    files: &[(String, Vec<u8>)],
) -> Result<PathBuf> {
    if files.is_empty() {
        let dest = dest_dir.join(unique_name(dest_dir, stem, ".md")?);
        crate::util::write_atomic(&dest, md.as_bytes())?;
        return Ok(dest);
    }
    let dest = dest_dir.join(unique_name(dest_dir, stem, ".zip")?);
    let mut zip = ZipOut::create(&dest)?;
    let result = (|| {
        zip.bytes(&format!("{stem}.md"), md.as_bytes())?;
        for (name, bytes) in files {
            zip.bytes(name, bytes)?;
        }
        zip.finish()
    })();
    if result.is_err() {
        let _ = fs::remove_file(&dest);
    }
    result.map(|()| dest)
}

/// The note as text blocks for the PDF: headings, paragraphs, list items,
/// quotes and code lines. Pictures and front matter are left out; a first
/// heading equal to the title is not repeated.
pub(super) fn pdf_blocks(text: &str, title: &str) -> Vec<Block> {
    let arena = Arena::new();
    let root = crate::markdown::parse(&arena, text);
    let mut out = Vec::new();
    collect_blocks(root, &mut out, false);
    if out
        .first()
        .is_some_and(|b| b.kind == BlockKind::Heading(1) && b.text.trim() == title.trim())
    {
        out.remove(0);
    }
    out
}

fn collect_blocks<'a>(node: &'a AstNode<'a>, out: &mut Vec<Block>, quote: bool) {
    for child in node.children() {
        let value = child.data().value.clone();
        match value {
            NodeValue::FrontMatter(_) | NodeValue::HtmlBlock(_) => {}
            NodeValue::Heading(h) => push(out, BlockKind::Heading(h.level), inline_text(child)),
            NodeValue::Paragraph => {
                let kind = if quote {
                    BlockKind::Quote
                } else {
                    BlockKind::Paragraph
                };
                push(out, kind, inline_text(child));
            }
            NodeValue::Item(_) | NodeValue::TaskItem(_) => {
                let mark = match &value {
                    NodeValue::TaskItem(t) if t.symbol.is_some() => "[x] ",
                    NodeValue::TaskItem(_) => "[ ] ",
                    _ => "",
                };
                for (i, part) in child.children().enumerate() {
                    if matches!(part.data().value, NodeValue::Paragraph) {
                        let mark = if i == 0 { mark } else { "" };
                        let text = format!("{mark}{}", inline_text(part));
                        push(out, BlockKind::ListItem, text);
                    } else {
                        // A nested list.
                        collect_blocks(part, out, quote);
                    }
                }
            }
            NodeValue::CodeBlock(c) => {
                for line in c.literal.lines() {
                    push(out, BlockKind::Meta, line.to_owned());
                }
            }
            NodeValue::Table(_) => {
                for row in child.children() {
                    let cells: Vec<String> = row.children().map(inline_text).collect();
                    push(out, BlockKind::Paragraph, cells.join("  |  "));
                }
            }
            NodeValue::BlockQuote | NodeValue::MultilineBlockQuote(_) | NodeValue::Alert(_) => {
                collect_blocks(child, out, true)
            }
            _ => collect_blocks(child, out, quote),
        }
    }
}

fn push(out: &mut Vec<Block>, kind: BlockKind, text: String) {
    let text = text.split_whitespace().collect::<Vec<_>>().join(" ");
    if !text.is_empty() {
        out.push(Block { kind, text });
    }
}

/// The visible text of inline content; pictures are left out.
fn inline_text<'a>(node: &'a AstNode<'a>) -> String {
    let mut s = String::new();
    for d in node.descendants().skip(1) {
        if d.ancestors()
            .skip(1)
            .take_while(|a| !std::ptr::eq(*a, node))
            .any(|a| matches!(a.data().value, NodeValue::Image(_)))
        {
            continue;
        }
        match &d.data().value {
            NodeValue::Text(t) => s.push_str(t),
            NodeValue::Code(c) => s.push_str(&c.literal),
            NodeValue::Math(m) => s.push_str(&m.literal),
            NodeValue::SoftBreak | NodeValue::LineBreak => s.push(' '),
            _ => {}
        }
    }
    s
}
