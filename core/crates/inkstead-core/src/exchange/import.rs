// SPDX-License-Identifier: GPL-3.0-or-later

//! Import (ORG-15, ORG-16, SYN-22): a `.zip` or a folder comes in as one
//! new folder of the library.
//!
//! Everything is first unpacked or copied into `.inkstead/import-tmp/<id>/`
//! and checked there; only then is the folder moved into place in one step
//! and the library reads it like any change made outside the app. An import
//! that fails leaves nothing behind.
//!
//! Notebooks always come in as copies: they get new notebook and page ids,
//! so importing the same export twice, or into the library it came from,
//! gives two independent notebooks. Links in notes keep pointing where they
//! pointed in the source: a link that would now reach an item outside the
//! imported folder (a note of the same name elsewhere in the library) is
//! rewritten to the imported item's path.

use std::collections::{BTreeSet, HashMap, HashSet};
use std::ffi::OsStr;
use std::fs;
use std::io::{self, Read as _, Seek as _, Write as _};
use std::path::{Component, Path, PathBuf};

use super::EXPORT_MARKER;
use super::EXPORT_README;
use super::export::skipped_name;
use crate::book::BookFile;
use crate::doc::notebook::{BOOK_FILE, NOTEBOOK_EXTENSION};
use crate::error::{Error, IoContext, Result};
use crate::ids::{NotebookId, PageId};
use crate::library::{INKSTEAD_DIR, Library};
use crate::markdown::links::{extract, has_scheme};
use crate::paths;
use crate::relink::rewrite;
use crate::resolve::Resolver;
use crate::text::nfc;
use crate::util::{safe_file_stem, unique_name};

/// Staging folder under `.inkstead/`.
const IMPORT_TMP: &str = "import-tmp";
/// Obsidian's settings folder, and its trash.
const OBSIDIAN_DIR: &str = ".obsidian";
const OBSIDIAN_TRASH: &str = ".trash";
/// An archive may unpack to at most this many times its own size (a zip
/// bomb stops here), and never to more than this many bytes.
const MAX_RATIO: u64 = 100;
const MAX_UNPACKED: u64 = 64 * 1024 * 1024 * 1024;
/// Entries per list in the report; the counts are always complete.
pub(super) const MAX_LISTED: usize = 200;

/// Where an import came from.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ImportSource {
    /// A `.zip` that Inkstead exported.
    Inkstead,
    /// An Obsidian vault, as a folder or zipped.
    Obsidian,
    /// Any other `.zip` or folder.
    Folder,
    /// An Evernote export (`.enex`), one notebook per file.
    Evernote,
    /// A OneNote page or section saved as a web page (`.mht`).
    OneNote,
}

/// Why something was not taken over.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ImportIssueKind {
    /// A path that would leave the import folder (`..`, absolute) or a
    /// symbolic link.
    UnsafePath,
    /// A password-protected entry.
    Encrypted,
    /// An entry that could not be read.
    Unreadable,
    /// Settings of another app (`.obsidian/`) or of another library
    /// (`.inkstead/`), which do not apply here.
    AppSettings,
    /// Obsidian's trash.
    Trash,
    /// A link whose target is not in the import.
    UnresolvedLink,
    /// Encrypted text in a note (Evernote's `en-crypt`); left out.
    EncryptedText,
    /// A picture or file that a note shows but the export does not hold.
    MissingAttachment,
    /// Content Inkstead does not show (an embedded object or frame); the
    /// detail names it.
    Unsupported,
    /// A link to a note in the other app that is not in this export; its
    /// text is kept.
    AppLink,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportIssue {
    pub kind: ImportIssueKind,
    /// The entry in the source, or for a link the item path of the note.
    pub path: String,
    /// For a link: its target as written.
    pub detail: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ImportReport {
    pub source: ImportSource,
    /// Item path of the new folder.
    pub folder: String,
    pub notes: u32,
    pub notebooks: u32,
    /// Pictures, PDFs and other files.
    pub files: u32,
    pub folders: u32,
    /// Links rewritten so they still reach the imported item.
    pub relinked: u32,
    /// What was left out, and links that reach nothing; at most 200.
    pub issues: Vec<ImportIssue>,
    /// All issues, also those not listed.
    pub issue_count: u32,
    pub unresolved_links: u32,
    /// Obsidian community plugins named in the vault, which Inkstead does
    /// not run.
    pub plugins: Vec<String>,
}

impl ImportReport {
    pub(super) fn new(source: ImportSource) -> Self {
        ImportReport {
            source,
            folder: String::new(),
            notes: 0,
            notebooks: 0,
            files: 0,
            folders: 0,
            relinked: 0,
            issues: Vec::new(),
            issue_count: 0,
            unresolved_links: 0,
            plugins: Vec::new(),
        }
    }

    pub(super) fn issue(&mut self, kind: ImportIssueKind, path: &str, detail: &str) {
        crate::import_runs::issue(&format!("{kind:?}"), 1);
        self.issue_count += 1;
        if kind == ImportIssueKind::UnresolvedLink {
            self.unresolved_links += 1;
        }
        if self.issues.len() < MAX_LISTED {
            self.issues.push(ImportIssue {
                kind,
                path: path.to_owned(),
                detail: detail.to_owned(),
            });
        }
    }
}

/// Removes the staging folder when the import ends, however it ends.
pub(super) struct Staging(pub(super) PathBuf);

impl Drop for Staging {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

impl Library {
    /// Imports a `.zip` into a new folder in `parent`: an Inkstead export
    /// (its top folder), an Obsidian vault or any zipped folder.
    /// A `.zip.age` path requires a password.
    pub fn import_archive(&self, zip_path: &Path, parent: &str) -> Result<ImportReport> {
        self.track_import("archive", || self.import_archive_inner(zip_path, parent))
    }

    fn import_archive_inner(&self, zip_path: &Path, parent: &str) -> Result<ImportReport> {
        if encrypted_archive_stem(zip_path).is_some() {
            return Err(Error::PasswordRequired);
        }
        let file = fs::File::open(zip_path).at(zip_path)?;
        let staging = self.staging()?;
        self.import_zip(zip_path, file, parent, &staging)
    }

    /// Imports a passphrase-encrypted age ZIP as a copy into `parent`.
    /// Verifies the entire age stream before unpacking it. An empty
    /// password gives `PasswordRequired`, and a wrong one gives `WrongPassword`.
    pub fn import_encrypted_archive(
        &self,
        zip_path: &Path,
        parent: &str,
        password: &str,
    ) -> Result<ImportReport> {
        self.track_import("encrypted_archive", || {
            self.import_encrypted_archive_inner(zip_path, parent, password)
        })
    }

    fn import_encrypted_archive_inner(
        &self,
        zip_path: &Path,
        parent: &str,
        password: &str,
    ) -> Result<ImportReport> {
        if password.is_empty() {
            return Err(Error::PasswordRequired);
        }
        let staging = self.staging()?;
        let file = decrypt_zip(zip_path, password, &staging.0)?;
        self.import_zip(zip_path, file, parent, &staging)
    }

    fn import_zip(
        &self,
        zip_path: &Path,
        file: fs::File,
        parent: &str,
        staging: &Staging,
    ) -> Result<ImportReport> {
        let mut report = ImportReport::new(ImportSource::Folder);
        let unpacked = staging.0.join("in");
        fs::create_dir_all(&unpacked).at(&unpacked)?;
        unzip_file(zip_path, file, &unpacked, &mut report)?;
        let marked = unpacked.join(EXPORT_MARKER).is_file();
        if marked {
            report.source = ImportSource::Inkstead;
            let _ = fs::remove_file(unpacked.join(EXPORT_MARKER));
            let _ = fs::remove_file(unpacked.join(EXPORT_README));
        }
        let stem = encrypted_archive_stem(zip_path)
            .or_else(|| zip_path.file_stem())
            .map(|s| nfc(&s.to_string_lossy()))
            .unwrap_or_default();
        let (top, name) = match single_folder(&unpacked) {
            Some(only) => {
                let name = nfc(&only.file_name().unwrap_or_default().to_string_lossy());
                (only, name)
            }
            None => (unpacked.clone(), stem),
        };
        self.finish_import(&top, &name, parent, report, &[])
    }

    /// Imports a folder, usually an Obsidian vault, as a copy into a new
    /// folder in `parent`. The source is not changed.
    pub fn import_folder(&self, source: &Path, parent: &str) -> Result<ImportReport> {
        self.track_import("folder", || self.import_folder_inner(source, parent))
    }

    fn import_folder_inner(&self, source: &Path, parent: &str) -> Result<ImportReport> {
        let meta = fs::metadata(source).at(source)?;
        if !meta.is_dir() {
            return Err(Error::InvalidArgument(format!(
                "{} is not a folder",
                source.display()
            )));
        }
        if let (Ok(src), Ok(root)) = (source.canonicalize(), self.root().canonicalize())
            && (src.starts_with(&root) || root.starts_with(&src))
        {
            return Err(Error::InvalidArgument(
                "a folder inside this library, or around it, cannot be imported".into(),
            ));
        }
        let staging = self.staging()?;
        let mut report = ImportReport::new(ImportSource::Folder);
        let name = nfc(&source.file_name().unwrap_or_default().to_string_lossy());
        let top = staging.0.join("in");
        copy_tree(source, &top, "", &mut report)?;
        self.finish_import(&top, &name, parent, report, &[])
    }

    pub(super) fn staging(&self) -> Result<Staging> {
        let tmp = self.root().join(INKSTEAD_DIR).join(IMPORT_TMP);
        let dir = tmp.join(crate::util::hex(&crate::sync::crypto::random::<8>()));
        fs::create_dir_all(&dir).at(&dir)?;
        Ok(Staging(dir))
    }

    /// Checks and fixes the unpacked folder `top`, then moves it to
    /// `<parent>/<name>` (" (2)" when taken) and reads it into the library.
    /// Moves the staged folder `top` into place as `name` in `parent`.
    /// `planned` are notebooks (paths relative to `top`) that the caller
    /// writes into the folder afterwards: links to them count as links
    /// into the import.
    pub(super) fn finish_import(
        &self,
        top: &Path,
        name: &str,
        parent: &str,
        mut report: ImportReport,
        planned: &[String],
    ) -> Result<ImportReport> {
        let parent = paths::normalize(parent)?;
        let obsidian = top.join(OBSIDIAN_DIR);
        if obsidian.is_dir() {
            report.source = ImportSource::Obsidian;
            report.plugins = obsidian_plugins(&obsidian);
            report.issue(ImportIssueKind::AppSettings, OBSIDIAN_DIR, "");
            fs::remove_dir_all(&obsidian).at(&obsidian)?;
        }
        let trash = top.join(OBSIDIAN_TRASH);
        if report.source == ImportSource::Obsidian && trash.is_dir() {
            report.issue(ImportIssueKind::Trash, OBSIDIAN_TRASH, "");
            fs::remove_dir_all(&trash).at(&trash)?;
        }
        let other = top.join(INKSTEAD_DIR);
        if other.is_dir() {
            report.issue(ImportIssueKind::AppSettings, INKSTEAD_DIR, "");
            fs::remove_dir_all(&other).at(&other)?;
        }
        give_new_ids(top)?;

        let dir = {
            let item = if parent.is_empty() {
                None
            } else {
                Some(self.item(&parent)?)
            };
            if item
                .as_ref()
                .is_some_and(|i| i.kind != crate::ItemKind::Folder)
            {
                return Err(Error::InvalidArgument(format!("{parent} is not a folder")));
            }
            paths::fs_path(self.root(), &parent)
        };
        let stem = safe_file_stem(if name.is_empty() { "Import" } else { name });
        let _guard = self.lock_tree();
        let folder_name = unique_name(&dir, &stem, "")?;
        let folder = paths::join(&parent, &folder_name);

        let items = staged_items(top, "");
        for (_, kind) in &items {
            match kind {
                crate::ItemKind::Note => report.notes += 1,
                crate::ItemKind::Notebook => report.notebooks += 1,
                crate::ItemKind::Folder => report.folders += 1,
                _ => report.files += 1,
            }
        }
        if report.notebooks > 0 || !planned.is_empty() {
            self.check_import_notebooks_arrival_locked(&parent)?;
        }
        let mut items = items;
        items.extend(
            planned
                .iter()
                .map(|p| (p.clone(), crate::ItemKind::Notebook)),
        );
        self.fix_links(top, &folder, &items, &mut report)?;

        let dest = dir.join(&folder_name);
        self.exchange_counts(&report)?;
        self.imported_bundle(top, &folder, "staged")?;
        let before = self.tree();
        fs::rename(top, &dest).at(&dest)?;
        report.folder = folder;
        self.reconcile_locked(true, &HashSet::new())?;
        for (rel, kind) in items {
            if kind == crate::ItemKind::Notebook && !planned.contains(&rel) {
                let path = paths::join(&report.folder, &rel);
                if self
                    .tree()
                    .id_at(&path)
                    .is_some_and(|id| before.entry(id).is_none())
                {
                    self.imported_notebook(&path)?;
                }
            }
        }
        Ok(report)
    }

    /// Reports links that reach nothing in the import, and rewrites those
    /// that would reach something else once the folder is in the library.
    fn fix_links(
        &self,
        top: &Path,
        folder: &str,
        items: &[(String, crate::ItemKind)],
        report: &mut ImportReport,
    ) -> Result<()> {
        let targets = items
            .iter()
            .filter(|(_, k)| *k != crate::ItemKind::Folder)
            .map(|(p, _)| paths::join(folder, p));
        let own = Resolver::new(targets.clone());
        let mut all = Resolver::new(self.walk("")?.into_iter().map(|s| s.path));
        for t in targets {
            all.add(t);
        }
        for (rel, kind) in items {
            if *kind != crate::ItemKind::Note {
                continue;
            }
            let abs = top.join(rel);
            let Ok(text) = fs::read_to_string(&abs) else {
                continue;
            };
            let src = paths::join(folder, rel);
            let mut edits: Vec<(std::ops::Range<usize>, String)> = Vec::new();
            for link in extract(&text).links {
                if link.target.trim().is_empty() || has_scheme(&link.target) {
                    continue;
                }
                let Some(target) = own.resolve(&link.target, &src) else {
                    report.issue(ImportIssueKind::UnresolvedLink, &src, &link.target);
                    continue;
                };
                let Some(range) = link.target_range.clone() else {
                    continue;
                };
                let written = &text[range.clone()];
                if let Some(new) = rewrite(&link, written, &src, &target, &all) {
                    edits.push((range, new));
                }
            }
            if !edits.is_empty() {
                report.relinked += edits.len() as u32;
                let mut out = text.clone();
                edits.sort_by_key(|e| std::cmp::Reverse(e.0.start));
                for (range, new) in edits {
                    out.replace_range(range, &new);
                }
                crate::util::write_atomic(&abs, out.as_bytes())?;
            }
        }
        Ok(())
    }
}

fn encrypted_archive_stem(path: &Path) -> Option<&OsStr> {
    let zip = Path::new(path.file_stem()?);
    if path.extension()?.eq_ignore_ascii_case("age") && zip.extension()?.eq_ignore_ascii_case("zip")
    {
        zip.file_stem()
    } else {
        None
    }
}

fn decrypt_zip(path: &Path, password: &str, scratch: &Path) -> Result<fs::File> {
    let damaged = |e: &dyn std::fmt::Display| Error::Format {
        path: path.to_owned(),
        message: format!("invalid encrypted archive: {e}"),
    };
    let input = fs::File::open(path).at(path)?;
    let reader = age::armor::ArmoredReader::new(input);
    let decryptor = age::Decryptor::new_buffered(reader).map_err(|e| damaged(&e))?;
    if !decryptor.is_scrypt() {
        return Err(damaged(
            &"expected an age archive encrypted with a password",
        ));
    }
    let identity = crate::vault::passphrase_identity(password);
    let mut stream = decryptor
        .decrypt(std::iter::once(&identity as &dyn age::Identity))
        .map_err(|e| match e {
            age::DecryptError::DecryptionFailed
            | age::DecryptError::NoMatchingKeys
            | age::DecryptError::KeyDecryptionFailed => Error::WrongPassword,
            other => damaged(&other),
        })?;

    // The ZIP reader needs a seekable input. The scratch file is removed
    // by the OS when closed, including if reading or unpacking fails.
    let mut zip = tempfile::tempfile_in(scratch).at(scratch)?;
    let mut buf = [0; 64 * 1024];
    loop {
        let n = match stream.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => n,
            Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
            Err(e) => return Err(damaged(&e)),
        };
        zip.write_all(&buf[..n]).at(scratch)?;
    }
    zip.rewind().at(scratch)?;
    Ok(zip)
}

/// The one folder that `dir` holds, when it holds nothing else.
fn single_folder(dir: &Path) -> Option<PathBuf> {
    let entries: Vec<_> = fs::read_dir(dir).ok()?.filter_map(|e| e.ok()).collect();
    match entries.as_slice() {
        [only] if only.file_type().is_ok_and(|t| t.is_dir()) => {
            let name = only.file_name().to_string_lossy().into_owned();
            // A zipped notebook or vault settings folder is content, not a
            // wrapper.
            if name.ends_with(&format!(".{NOTEBOOK_EXTENSION}")) || name.starts_with('.') {
                None
            } else {
                Some(only.path())
            }
        }
        _ => None,
    }
}

/// True for a relative entry name made only of normal parts.
fn safe_entry(path: &Path) -> bool {
    !path.as_os_str().is_empty() && path.components().all(|c| matches!(c, Component::Normal(_)))
}

pub(super) fn unzip(zip_path: &Path, dest: &Path, report: &mut ImportReport) -> Result<()> {
    let file = fs::File::open(zip_path).at(zip_path)?;
    unzip_file(zip_path, file, dest, report)
}

fn unzip_file(
    zip_path: &Path,
    file: fs::File,
    dest: &Path,
    report: &mut ImportReport,
) -> Result<()> {
    let packed = file.metadata().at(zip_path)?.len();
    let limit = packed
        .saturating_mul(MAX_RATIO)
        .clamp(1 << 20, MAX_UNPACKED);
    let bad = |e: zip::result::ZipError| Error::Format {
        path: zip_path.to_owned(),
        message: format!("not a zip archive: {e}"),
    };
    let mut zip = zip::ZipArchive::new(io::BufReader::new(file)).map_err(bad)?;
    let mut written: u64 = 0;
    for i in 0..zip.len() {
        let raw = zip.by_index_raw(i).map_err(bad)?;
        let name = raw.name().map(|n| n.into_owned()).unwrap_or_default();
        let encrypted = raw.encrypted();
        let symlink = raw.is_symlink();
        let is_dir = raw.is_dir();
        let declared = raw.size();
        let enclosed = raw.enclosed_name();
        drop(raw);
        let parts: Vec<&str> = name.split(['/', '\\']).filter(|p| !p.is_empty()).collect();
        if parts.iter().any(|p| skipped_name(p)) {
            continue;
        }
        let absolute = name.starts_with(['/', '\\']) || name.contains(':');
        let Some(rel) = enclosed.filter(|p| safe_entry(p) && !symlink && !absolute) else {
            report.issue(ImportIssueKind::UnsafePath, &name, "");
            continue;
        };
        if encrypted {
            report.issue(ImportIssueKind::Encrypted, &name, "");
            continue;
        }
        let target = dest.join(&rel);
        if is_dir {
            fs::create_dir_all(&target).at(&target)?;
            continue;
        }
        if written.saturating_add(declared) > limit {
            return Err(too_large(zip_path));
        }
        if let Some(dir) = target.parent() {
            fs::create_dir_all(dir).at(dir)?;
        }
        let mut entry = match zip.by_index(i) {
            Ok(e) => e,
            Err(_) => {
                report.issue(ImportIssueKind::Unreadable, &name, "");
                continue;
            }
        };
        let mut out = fs::File::create(&target).at(&target)?;
        // The declared size can lie; the copy stops at the limit anyway.
        let left = limit - written;
        let copied = io::copy(&mut (&mut entry).take(left + 1), &mut out);
        match copied {
            Ok(n) if n > left => {
                return Err(too_large(zip_path));
            }
            Ok(n) => written += n,
            Err(_) => {
                drop(out);
                let _ = fs::remove_file(&target);
                report.issue(ImportIssueKind::Unreadable, &name, "");
            }
        }
    }
    Ok(())
}

fn too_large(path: &Path) -> Error {
    Error::InvalidArgument(format!(
        "{} unpacks to much more than its own size",
        path.display()
    ))
}

/// Copies a folder tree; symbolic links are not followed.
fn copy_tree(from: &Path, to: &Path, rel: &str, report: &mut ImportReport) -> Result<()> {
    fs::create_dir_all(to).at(to)?;
    for entry in fs::read_dir(from).at(from)?.filter_map(|e| e.ok()) {
        let name = entry.file_name().to_string_lossy().into_owned();
        let inner = if rel.is_empty() {
            name.clone()
        } else {
            format!("{rel}/{name}")
        };
        if skipped_name(&name) || (rel.is_empty() && name == ".git") {
            continue;
        }
        let Ok(ft) = entry.file_type() else {
            report.issue(ImportIssueKind::Unreadable, &inner, "");
            continue;
        };
        if ft.is_symlink() {
            report.issue(ImportIssueKind::UnsafePath, &inner, "");
        } else if ft.is_dir() {
            copy_tree(&entry.path(), &to.join(&name), &inner, report)?;
        } else if ft.is_file() {
            let dest = to.join(&name);
            if fs::copy(entry.path(), &dest).is_err() {
                let _ = fs::remove_file(&dest);
                report.issue(ImportIssueKind::Unreadable, &inner, "");
            }
        }
    }
    Ok(())
}

/// Community plugins listed in `.obsidian/community-plugins.json`.
fn obsidian_plugins(dir: &Path) -> Vec<String> {
    let Ok(text) = fs::read_to_string(dir.join("community-plugins.json")) else {
        return Vec::new();
    };
    let list: Vec<String> = serde_json::from_str(&text).unwrap_or_default();
    let set: BTreeSet<String> = list.into_iter().filter(|p| !p.trim().is_empty()).collect();
    set.into_iter().collect()
}

/// Notes, notebooks, files and folders in a staged tree, as relative item
/// paths, without descending into notebooks. Hidden names are skipped, as
/// the library hides them.
fn staged_items(dir: &Path, rel: &str) -> Vec<(String, crate::ItemKind)> {
    let mut out = Vec::new();
    let Ok(entries) = fs::read_dir(dir) else {
        return out;
    };
    let mut entries: Vec<_> = entries.filter_map(|e| e.ok()).collect();
    entries.sort_by_key(|e| e.file_name());
    for entry in entries {
        let name = nfc(&entry.file_name().to_string_lossy());
        if name.starts_with('.') {
            continue;
        }
        let Ok(ft) = entry.file_type() else { continue };
        let inner = paths::join(rel, &name);
        if ft.is_dir() {
            if name.ends_with(&format!(".{NOTEBOOK_EXTENSION}"))
                && crate::vault::files::file_exists(&entry.path().join(BOOK_FILE))
            {
                out.push((inner, crate::ItemKind::Notebook));
            } else {
                out.push((inner.clone(), crate::ItemKind::Folder));
                out.extend(staged_items(&entry.path(), &inner));
            }
        } else if ft.is_file() {
            let kind = if name.to_lowercase().ends_with(".md") {
                crate::ItemKind::Note
            } else {
                crate::ItemKind::File
            };
            out.push((inner, kind));
        }
    }
    out
}

/// Gives every notebook and every handwriting page in `top` a fresh id:
/// the ids are replaced in all text files of the import (book.json, pages,
/// links in notes) and in file names.
fn give_new_ids(top: &Path) -> Result<()> {
    let mut ids: HashMap<String, String> = HashMap::new();
    collect_ids(top, &mut ids);
    if ids.is_empty() {
        return Ok(());
    }
    replace_ids(top, &ids)
}

fn collect_ids(dir: &Path, ids: &mut HashMap<String, String>) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    let book = dir.join(BOOK_FILE);
    if let Ok(bytes) = fs::read(&book)
        && let Ok(parsed) = BookFile::parse(&bytes, &book)
    {
        ids.insert(parsed.id.to_string(), NotebookId::generate().to_string());
        for page in parsed.pages {
            ids.insert(page.id.to_string(), PageId::generate().to_string());
        }
    }
    for entry in entries.filter_map(|e| e.ok()) {
        let path = entry.path();
        let Ok(ft) = entry.file_type() else { continue };
        if ft.is_dir() {
            collect_ids(&path, ids);
        } else if ft.is_file()
            && path.extension().is_some_and(|e| e == "inkj")
            && let Ok(text) = fs::read_to_string(&path)
            && let Ok(v) = serde_json::from_str::<serde_json::Value>(&text)
            && let Some(id) = v.pointer("/page/id").and_then(|i| i.as_str())
            && PageId::parse(id).is_ok()
            && !ids.contains_key(id)
        {
            ids.insert(id.to_owned(), PageId::generate().to_string());
        }
    }
}

const ID_TEXT: &[&str] = &["md", "json", "inkj", "svg", "txt", "jsonl"];

fn replace_ids(dir: &Path, ids: &HashMap<String, String>) -> Result<()> {
    let entries: Vec<_> = fs::read_dir(dir).at(dir)?.filter_map(|e| e.ok()).collect();
    for entry in entries {
        let mut path = entry.path();
        let Ok(ft) = entry.file_type() else { continue };
        let name = entry.file_name().to_string_lossy().into_owned();
        let renamed = ids
            .iter()
            .find(|(old, _)| name.contains(old.as_str()))
            .map(|(old, new)| name.replace(old.as_str(), new));
        if let Some(new_name) = renamed {
            let to = dir.join(new_name);
            fs::rename(&path, &to).at(&to)?;
            path = to;
        }
        if ft.is_dir() {
            replace_ids(&path, ids)?;
            continue;
        }
        let text_like = path
            .extension()
            .and_then(|e| e.to_str())
            .is_some_and(|e| ID_TEXT.contains(&e.to_lowercase().as_str()));
        if !ft.is_file() || !text_like {
            continue;
        }
        let Ok(text) = fs::read_to_string(&path) else {
            continue;
        };
        let mut out = text.clone();
        for (old, new) in ids {
            if out.contains(old.as_str()) {
                out = out.replace(old.as_str(), new);
            }
        }
        if out != text {
            crate::util::write_atomic(&path, out.as_bytes())?;
        }
    }
    Ok(())
}
