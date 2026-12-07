// SPDX-License-Identifier: GPL-3.0-or-later

//! Export (SYN-21): new files in a folder the app chose, never in the
//! library. Notebooks reuse the vector PDF of PEN-20 and the page SVG;
//! notes go through the core's text PDF, so the result is the same on
//! every platform.

use std::collections::HashMap;
use std::fs;
use std::io::{self, Seek, Write};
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
}

impl Default for ExportOptions {
    fn default() -> Self {
        ExportOptions {
            dpi: 300,
            with_history: false,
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
struct ZipOut<W: Write + Seek> {
    zip: zip::ZipWriter<W>,
    path: PathBuf,
}

fn zip_err(e: zip::result::ZipError) -> Error {
    Error::InvalidArgument(format!("zip: {e}"))
}

impl ZipOut<fs::File> {
    fn create(path: &Path) -> Result<Self> {
        let file = fs::File::create(path).at(path)?;
        Ok(Self::new(zip::ZipWriter::new(file), path))
    }
}

impl<W: Write + Seek> ZipOut<W> {
    fn new(zip: zip::ZipWriter<W>, path: &Path) -> Self {
        Self {
            zip,
            path: path.to_owned(),
        }
    }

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

    fn finish(self) -> Result<W> {
        self.zip.finish().map_err(zip_err)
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

    /// Exports the whole library as a binary age v1 archive encrypted with
    /// a non-empty password (scrypt). The ZIP streams directly into age.
    /// Encrypted notes stay sealed and library key files are excluded, as in a plain export.
    pub fn export_encrypted_library(
        &self,
        dest_dir: &Path,
        with_history: bool,
        password: &str,
    ) -> Result<PathBuf> {
        if password.is_empty() {
            return Err(Error::PasswordRequired);
        }
        fs::create_dir_all(dest_dir).at(dest_dir)?;
        self.save_for_zip_export("")?;
        let (top, stem) = self.zip_export_names("");
        let dest = dest_dir.join(unique_name(dest_dir, &stem, ".zip.age")?);
        let mut tmp = tempfile::Builder::new()
            .prefix("export-")
            .suffix(".inkstead-tmp")
            .tempfile_in(dest_dir)
            .at(dest_dir)?;

        let recipient = crate::vault::passphrase_recipient(password);
        let encryptor =
            age::Encryptor::with_recipients(std::iter::once(&recipient as &dyn age::Recipient))
                .map_err(|e| Error::Format {
                    path: dest.clone(),
                    message: format!("could not encrypt the archive: {e}"),
                })?;
        let writer = encryptor.wrap_output(tmp.as_file_mut()).at(&dest)?;
        let mut zip = ZipOut::new(zip::ZipWriter::new_stream(writer), &dest);
        self.write_zip_tree(&mut zip, "", &top, with_history)?;
        zip.finish()?.into_inner().finish().at(&dest)?;
        tmp.as_file().sync_all().at(&dest)?;

        tmp.persist_noclobber(&dest)
            .map_err(|e| e.error)
            .at(&dest)?;
        Ok(dest)
    }

    fn save_for_zip_export(&self, rel: &str) -> Result<()> {
        // Edits still in memory go to disk first.
        for (path, note) in self.open_notes() {
            if paths::is_within(&path, rel) || rel.is_empty() {
                note.save()?;
            }
        }
        for book in self.open_notebooks() {
            book.lock().unwrap_or_else(|e| e.into_inner()).save()?;
        }
        Ok(())
    }

    fn zip_export_names(&self, rel: &str) -> (String, String) {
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
        (top, file_stem)
    }

    /// A folder (or the library for `""`) as `<name>.zip`, with every
    /// readable file under one top folder.
    fn export_zip(&self, rel: &str, dest_dir: &Path, options: &ExportOptions) -> Result<PathBuf> {
        self.save_for_zip_export(rel)?;
        let (top, file_stem) = self.zip_export_names(rel);
        let dest = dest_dir.join(unique_name(dest_dir, &file_stem, ".zip")?);
        // A temporary file of this export's own: a new name with a random part, made only where nothing is,
        // so no other file (or another export of the same folder) is ever written over or removed.
        let tmp = dest.with_extension(format!(
            "zip.{}.inkstead-tmp",
            crate::util::hex(&crate::sync::crypto::random::<8>())
        ));
        fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&tmp)
            .at(&tmp)?;
        let result = (|| {
            let mut zip = ZipOut::create(&tmp)?;
            self.write_zip_tree(&mut zip, rel, &top, options.with_history)?;
            zip.finish()?;
            // A file that appeared under this name since it was chosen is never replaced.
            place_new_file(&tmp, &dest)
        })();
        // Only this export's own temporary file, made above, whatever happened.
        let _ = fs::remove_file(&tmp);
        result.map(|()| dest)
    }

    fn write_zip_tree<W: Write + Seek>(
        &self,
        zip: &mut ZipOut<W>,
        rel: &str,
        top: &str,
        with_history: bool,
    ) -> Result<()> {
        zip.bytes(EXPORT_README, README.as_bytes())?;
        let source = paths::fs_path(self.root(), rel);
        zip.dir(&format!("{top}/"))?;
        let history = self.zip_tree(zip, &source, top, rel.is_empty(), with_history)?;
        // Written after the walk, so it says whether the history really is in the export.
        let marker = serde_json::json!({
            "format": "inkstead-export",
            "version": 1,
            "library": self.name(),
            "root": top,
            "history": rel.is_empty() && history,
        });
        zip.bytes(EXPORT_MARKER, marker.to_string().as_bytes())
    }

    /// Adds the folder `dir` to `zip`. Fails when any entry under it
    /// couldn't be read, so an export never leaves something out silently.
    /// True when the library's history went in too.
    fn zip_tree<W: Write + Seek>(
        &self,
        zip: &mut ZipOut<W>,
        dir: &Path,
        prefix: &str,
        library_root: bool,
        with_history: bool,
    ) -> Result<bool> {
        let mut skipped = 0u64;
        let mut history = false;
        self.zip_tree_in(
            zip,
            dir,
            prefix,
            library_root,
            with_history,
            &mut skipped,
            &mut history,
        )?;
        if skipped > 0 {
            return Err(Error::Io {
                path: dir.to_path_buf(),
                source: io::Error::other(format!(
                    "{skipped} item(s) couldn't be read, so no export was made"
                )),
            });
        }
        Ok(history)
    }

    /// The walk of [`Library::zip_tree`]: counts in `skipped` every entry
    /// it couldn't read, and goes on so the count is complete. Sets
    /// `history` when the library's history went in.
    #[allow(clippy::too_many_arguments)]
    fn zip_tree_in<W: Write + Seek>(
        &self,
        zip: &mut ZipOut<W>,
        dir: &Path,
        prefix: &str,
        library_root: bool,
        with_history: bool,
        skipped: &mut u64,
        history: &mut bool,
    ) -> Result<()> {
        let mut entries = Vec::new();
        for entry in fs::read_dir(dir).at(dir)? {
            match entry {
                Ok(entry) => entries.push(entry),
                Err(_) => *skipped += 1,
            }
        }
        *skipped += listing_errors_for_test(dir);
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let name = crate::text::nfc(&entry.file_name().to_string_lossy());
            let Ok(ft) = entry_type(&entry) else {
                *skipped += 1;
                continue;
            };
            if ft.is_symlink() || skipped_name(&name) {
                continue;
            }
            let inner = format!("{prefix}/{name}");
            if library_root && name == INKSTEAD_DIR {
                let crdt = entry.path().join(crate::library::CRDT_DIR);
                if with_history {
                    // No history folder means no history; one that can't be looked at counts as unread.
                    match fs::symlink_metadata(&crdt) {
                        Ok(meta) if meta.is_dir() => {
                            let at = format!("{inner}/{}", crate::library::CRDT_DIR);
                            zip.dir(&format!("{at}/"))?;
                            self.zip_tree_in(zip, &crdt, &at, false, false, skipped, &mut false)?;
                            *history = true;
                        }
                        Err(e) if e.kind() == io::ErrorKind::NotFound => {}
                        _ => *skipped += 1,
                    }
                }
                continue;
            }
            if ft.is_dir() {
                zip.dir(&format!("{inner}/"))?;
                self.zip_tree_in(
                    zip,
                    &entry.path(),
                    &inner,
                    false,
                    false,
                    skipped,
                    &mut false,
                )?;
            } else if ft.is_file() {
                zip.file(&inner, &entry.path())?;
            }
        }
        Ok(())
    }
}

/// Gives the finished export `tmp` the name `dest`, only when nothing has
/// that name: a hard link does it in one step; where a folder takes no hard
/// links, the export is copied into a file that must be new. The caller
/// removes `tmp`.
fn place_new_file(tmp: &Path, dest: &Path) -> Result<()> {
    let taken = || Error::Io {
        path: dest.to_path_buf(),
        source: io::Error::new(
            io::ErrorKind::AlreadyExists,
            "a file with this name appeared during the export, and it wasn't replaced",
        ),
    };
    match fs::hard_link(tmp, dest) {
        Ok(()) => return Ok(()),
        Err(e) if e.kind() == io::ErrorKind::AlreadyExists => return Err(taken()),
        Err(_) => {}
    }
    let mut out = match fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(dest)
    {
        Ok(f) => f,
        Err(e) if e.kind() == io::ErrorKind::AlreadyExists => return Err(taken()),
        Err(e) => return Err(e).at(dest),
    };
    let copied = fs::File::open(tmp)
        .and_then(|mut src| io::copy(&mut src, &mut out))
        .and_then(|_| out.sync_all());
    if let Err(e) = copied {
        // Only the file this call just made, so no half export keeps the name.
        drop(out);
        let _ = fs::remove_file(dest);
        return Err(e).at(dest);
    }
    Ok(())
}

/// The type of a directory entry for [`Library::zip_tree`].
#[cfg(not(test))]
fn entry_type(entry: &fs::DirEntry) -> io::Result<fs::FileType> {
    entry.file_type()
}

/// Listing errors beyond the real ones: none outside tests.
#[cfg(not(test))]
fn listing_errors_for_test(_: &Path) -> u64 {
    0
}

/// In tests, the entry at the one path a test names has a type that can't
/// be read.
#[cfg(test)]
fn entry_type(entry: &fs::DirEntry) -> io::Result<fs::FileType> {
    if zip_tree_tests::type_fails(&entry.path()) {
        return Err(io::Error::other("unreadable for this test"));
    }
    entry.file_type()
}

/// In tests, listing the one folder a test names has one entry that
/// errors.
#[cfg(test)]
fn listing_errors_for_test(dir: &Path) -> u64 {
    u64::from(zip_tree_tests::listing_fails(dir))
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
        zip.finish().map(drop)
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

#[cfg(test)]
mod zip_tree_tests {
    use std::cell::RefCell;

    use super::*;

    thread_local! {
        static TYPE_FAILS: RefCell<Option<PathBuf>> = const { RefCell::new(None) };
        static LISTING_FAILS: RefCell<Option<PathBuf>> = const { RefCell::new(None) };
    }

    pub(super) fn type_fails(path: &Path) -> bool {
        TYPE_FAILS.with(|t| t.borrow().as_deref() == Some(path))
    }

    pub(super) fn listing_fails(dir: &Path) -> bool {
        LISTING_FAILS.with(|l| l.borrow().as_deref() == Some(dir))
    }

    /// While alive, the entry at this full path has a type that can't be
    /// read.
    struct TypeFails;

    impl TypeFails {
        fn at(path: &Path) -> TypeFails {
            TYPE_FAILS.with(|t| *t.borrow_mut() = Some(path.to_path_buf()));
            TypeFails
        }
    }

    impl Drop for TypeFails {
        fn drop(&mut self) {
            TYPE_FAILS.with(|t| *t.borrow_mut() = None);
        }
    }

    /// While alive, listing the folder at this full path has an entry that
    /// errors.
    struct ListingFails;

    impl ListingFails {
        fn at(dir: &Path) -> ListingFails {
            LISTING_FAILS.with(|l| *l.borrow_mut() = Some(dir.to_path_buf()));
            ListingFails
        }
    }

    impl Drop for ListingFails {
        fn drop(&mut self) {
            LISTING_FAILS.with(|l| *l.borrow_mut() = None);
        }
    }

    fn options() -> ExportOptions {
        ExportOptions {
            dpi: 96,
            with_history: false,
        }
    }

    /// A made-up library with a folder of three notes, two of them in
    /// subfolders.
    fn library() -> (tempfile::TempDir, Library) {
        let root = tempfile::tempdir().unwrap();
        let lib = Library::open(root.path()).unwrap();
        lib.create_folder("", "Biology").unwrap();
        lib.create_folder("Biology", "Cells").unwrap();
        lib.create_folder("Biology", "Plants").unwrap();
        lib.create_note("Biology", "Intro").unwrap();
        lib.create_note("Biology/Cells", "Membrane").unwrap();
        lib.create_note("Biology/Plants", "Leaves").unwrap();
        (root, lib)
    }

    fn files_in(dir: &Path) -> Vec<String> {
        let mut v: Vec<String> = fs::read_dir(dir)
            .unwrap()
            .flatten()
            .map(|e| e.file_name().to_string_lossy().into_owned())
            .collect();
        v.sort();
        v
    }

    #[test]
    fn an_entry_that_cant_be_read_stops_the_export() {
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        let _fails = TypeFails::at(&lib.root().join("Biology/Cells/Membrane.md"));
        let err = lib
            .export_zip("Biology", out.path(), &options())
            .unwrap_err();
        assert!(
            err.to_string().contains("1 item(s) couldn't be read"),
            "{err}"
        );
        assert!(
            files_in(out.path()).is_empty(),
            "{:?}",
            files_in(out.path())
        );
    }

    #[test]
    fn every_entry_that_cant_be_read_is_counted() {
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        // One of each kind, in different subfolders.
        let _type = TypeFails::at(&lib.root().join("Biology/Cells/Membrane.md"));
        let _listing = ListingFails::at(&lib.root().join("Biology/Plants"));
        let err = lib
            .export_zip("Biology", out.path(), &options())
            .unwrap_err();
        assert!(
            err.to_string().contains("2 item(s) couldn't be read"),
            "{err}"
        );
        assert!(files_in(out.path()).is_empty());
    }

    #[test]
    fn a_listing_error_stops_the_export() {
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        let _fails = ListingFails::at(&lib.root().join("Biology/Plants"));
        let err = lib
            .export_zip("Biology", out.path(), &options())
            .unwrap_err();
        assert!(
            err.to_string().contains("1 item(s) couldn't be read"),
            "{err}"
        );
        assert!(files_in(out.path()).is_empty());
    }

    #[test]
    fn links_and_system_files_are_left_out_as_before() {
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        fs::write(lib.root().join("Biology/.DS_Store"), b"x").unwrap();
        #[cfg(unix)]
        std::os::unix::fs::symlink(
            lib.root().join("Biology/Intro.md"),
            lib.root().join("Biology/Link.md"),
        )
        .unwrap();
        let zip = lib.export_zip("Biology", out.path(), &options()).unwrap();
        assert!(zip.is_file());
        assert_eq!(files_in(out.path()).len(), 1);
    }

    #[cfg(unix)]
    #[test]
    fn a_file_that_cant_be_opened_already_stops_the_export() {
        use std::os::unix::fs::PermissionsExt;
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        let note = lib.root().join("Biology/Intro.md");
        fs::set_permissions(&note, fs::Permissions::from_mode(0o000)).unwrap();
        if fs::File::open(&note).is_ok() {
            eprintln!("SKIPPED (doesn't count): the file is still readable");
            return;
        }
        let result = lib.export_zip("Biology", out.path(), &options());
        fs::set_permissions(&note, fs::Permissions::from_mode(0o600)).unwrap();
        assert!(result.is_err());
        assert!(files_in(out.path()).is_empty());
    }

    fn with_history() -> ExportOptions {
        ExportOptions {
            dpi: 96,
            with_history: true,
        }
    }

    /// The `history` the export's marker says.
    fn marker_history(zip: &Path) -> bool {
        let mut archive = zip::ZipArchive::new(fs::File::open(zip).unwrap()).unwrap();
        let mut text = String::new();
        io::Read::read_to_string(&mut archive.by_name(EXPORT_MARKER).unwrap(), &mut text).unwrap();
        let marker: serde_json::Value = serde_json::from_str(&text).unwrap();
        marker["history"].as_bool().unwrap()
    }

    #[cfg(unix)]
    #[test]
    fn history_that_cant_be_looked_at_stops_the_export() {
        use std::os::unix::fs::PermissionsExt;
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        let hidden = lib.root().join(INKSTEAD_DIR);
        fs::create_dir_all(hidden.join(crate::library::CRDT_DIR)).unwrap();
        let mode = fs::metadata(&hidden).unwrap().permissions().mode();
        fs::set_permissions(&hidden, fs::Permissions::from_mode(0o000)).unwrap();
        if fs::symlink_metadata(hidden.join(crate::library::CRDT_DIR)).is_ok() {
            fs::set_permissions(&hidden, fs::Permissions::from_mode(mode)).unwrap();
            eprintln!("SKIPPED (doesn't count): the folder stays readable");
            return;
        }
        let result = lib.export_zip("", out.path(), &with_history());
        fs::set_permissions(&hidden, fs::Permissions::from_mode(mode)).unwrap();
        let err = result.unwrap_err();
        assert!(
            err.to_string().contains("1 item(s) couldn't be read"),
            "{err}"
        );
        assert!(
            files_in(out.path()).is_empty(),
            "{:?}",
            files_in(out.path())
        );
    }

    #[test]
    fn the_marker_says_whether_the_history_is_in_the_export() {
        let (_root, lib) = library();
        let crdt = lib.root().join(INKSTEAD_DIR).join(crate::library::CRDT_DIR);
        fs::create_dir_all(&crdt).unwrap();
        let out = tempfile::tempdir().unwrap();
        let zip = lib.export_zip("", out.path(), &with_history()).unwrap();
        assert!(marker_history(&zip));
        // No history folder: the export says it has no history.
        let away = crdt.with_file_name("crdt-away");
        fs::rename(&crdt, &away).unwrap();
        let out = tempfile::tempdir().unwrap();
        let zip = lib.export_zip("", out.path(), &with_history()).unwrap();
        fs::rename(&away, &crdt).unwrap();
        assert!(!marker_history(&zip));
    }

    #[test]
    fn a_finished_export_never_replaces_a_file() {
        let dir = tempfile::tempdir().unwrap();
        let tmp = dir.path().join("Biology.zip.inkstead-tmp");
        let dest = dir.path().join("Biology.zip");
        fs::write(&tmp, b"new").unwrap();
        fs::write(&dest, b"CANARY-TEXT old").unwrap();
        assert!(place_new_file(&tmp, &dest).is_err());
        assert_eq!(fs::read(&dest).unwrap(), b"CANARY-TEXT old");
        let fresh = dir.path().join("Biology 2.zip");
        place_new_file(&tmp, &fresh).unwrap();
        assert_eq!(fs::read(&fresh).unwrap(), b"new");
    }

    #[test]
    fn an_export_never_touches_another_file_by_its_temporary_name() {
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        // A file by the name exports used for their temporary file before.
        let other = out.path().join("Biology.zip.inkstead-tmp");
        fs::write(&other, b"CANARY-TEXT someone else's").unwrap();
        // A failed export leaves it as it was.
        {
            let _fails = TypeFails::at(&lib.root().join("Biology/Cells/Membrane.md"));
            assert!(lib.export_zip("Biology", out.path(), &options()).is_err());
        }
        assert_eq!(fs::read(&other).unwrap(), b"CANARY-TEXT someone else's");
        // So does one that works, and no temporary file of its own is left.
        let zip = lib.export_zip("Biology", out.path(), &options()).unwrap();
        assert!(zip.is_file());
        assert_eq!(fs::read(&other).unwrap(), b"CANARY-TEXT someone else's");
        assert_eq!(files_in(out.path()).len(), 2, "{:?}", files_in(out.path()));
    }

    #[test]
    fn encrypted_export_cleans_up_on_error_and_preserves_existing_exports() {
        let (_root, lib) = library();
        let out = tempfile::tempdir().unwrap();
        let password = "export password";
        let first = lib
            .export_encrypted_library(out.path(), false, password)
            .unwrap();
        let original = fs::read(&first).unwrap();
        {
            let _fails = TypeFails::at(&lib.root().join("Biology/Cells/Membrane.md"));
            assert!(
                lib.export_encrypted_library(out.path(), false, password)
                    .is_err()
            );
        }
        assert_eq!(files_in(out.path()).len(), 1);
        assert_eq!(fs::read(&first).unwrap(), original);
        let second = lib
            .export_encrypted_library(out.path(), false, password)
            .unwrap();
        assert!(second.to_str().unwrap().ends_with(" (2).zip.age"));
        assert_eq!(files_in(out.path()).len(), 2);
    }
}
