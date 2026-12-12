// SPDX-License-Identifier: GPL-3.0-or-later

//! A notebook moves as a single directory. Its content version covers the
//! directory identity, relative names, subdirectories and all authored files.
//! The private search index is outside the directory.
use super::*;
use crate::{
    NotebookId,
    book::BookFile,
    doc::notebook::{BOOK_FILE, book_doc_id},
    recognize::files,
};
use std::collections::HashSet;

impl Library {
    fn import_book_id(&self, id: &ItemId) -> Result<NotebookId> {
        self.tree()
            .entry(id)
            .and_then(|e| e.notebook.as_deref())
            .and_then(|s| NotebookId::parse(s).ok())
            .ok_or(Error::ImportUndoUnavailable)
    }

    pub(super) fn notebook_busy(&self, id: &ItemId) -> Result<bool> {
        let book = self.import_book_id(id)?;
        // Do not wait on a shared notebook mutex while a client holds it.
        if self.recorder.recording_notebook().as_ref() == Some(&book)
            || self.log().ink_is_open(&book_doc_id(&book))
        {
            return Ok(true);
        }
        Ok(self
            .docs_of(&self.tree(), id)?
            .iter()
            .any(|d| self.log().ink_is_open(d)))
    }

    pub(super) fn notebook_documents(&self, id: &ItemId) -> Result<String> {
        let mut docs = self.docs_of(&self.tree(), id)?;
        docs.sort();
        let mut hash = blake3::Hasher::new();
        for doc in docs {
            hash.update(blake3::hash(doc.as_bytes()).as_bytes());
            for update in self.log().read_doc(&doc)? {
                hash.update(blake3::hash(&update).as_bytes());
            }
        }
        Ok(hash.finalize().to_hex().to_string())
    }

    pub(super) fn output_version(
        &self,
        id: &ItemId,
        kind: ItemKind,
        path: &Path,
    ) -> Result<String> {
        if kind != ItemKind::Notebook {
            return version(path);
        }
        let expected = self.import_book_id(id)?;
        let book_path = path.join(BOOK_FILE);
        let book = BookFile::parse(&fs::read(&book_path).at(&book_path)?, &book_path)?;
        if book.id != expected {
            return Err(Error::ImportUndoUnavailable);
        }
        let pages = book.pages.into_iter().map(|p| p.id.to_string()).collect();
        let mut parts = BTreeMap::new();
        collect(path, "", &pages, &mut parts)?;
        let mut hash = blake3::Hasher::new();
        for (name, v) in parts {
            hash.update(blake3::hash(name.as_bytes()).as_bytes());
            hash.update(blake3::hash(v.as_bytes()).as_bytes());
        }
        Ok(hash.finalize().to_hex().to_string())
    }

    pub(crate) fn imported_notebook(&self, rel: &str) -> Result<()> {
        let Some(run) = self.active_run() else {
            return Ok(());
        };
        let tree = self.tree();
        let id = tree.id_at(rel);
        let dir = paths::fs_path(self.root(), rel);
        let mut rows = Vec::new();
        gather(&dir, rel, &mut rows)?;
        let (version, doc) = match id {
            Some(id) if !self.is_sealed(rel) => (
                self.output_version(id, ItemKind::Notebook, &dir)
                    .unwrap_or_default(),
                self.notebook_documents(id).ok(),
            ),
            _ => (String::new(), None),
        };
        let mut db = self.cache.conn();
        let tx = db.transaction()?;
        tx.execute(
            "INSERT OR IGNORE INTO import_files(run,name_hash,item,kind,version,doc)
             VALUES(?1,?2,?3,'notebook',?4,?5)",
            params![run, name_key(rel), id.map(ItemId::as_str), version, doc],
        )?;
        for (name, v) in rows {
            tx.execute(
                "INSERT INTO import_files(run,name_hash,kind,version) VALUES(?1,?2,'notebook_part',?3)
                 ON CONFLICT(run,name_hash) DO UPDATE SET kind='notebook_part' WHERE kind='staged'",
                params![run,name_key(&name),v])?;
        }
        tx.commit()?;
        Ok(())
    }
}

fn collect(
    dir: &Path,
    rel: &str,
    pages: &HashSet<String>,
    parts: &mut BTreeMap<String, String>,
) -> Result<()> {
    let meta = dir.symlink_metadata().at(dir)?;
    if !meta.is_dir() {
        return Err(Error::ImportUndoUnavailable);
    }
    parts.insert(rel.into(), file_identity(&meta));
    for e in fs::read_dir(dir).at(dir)? {
        let e = e.at(dir)?;
        let name = e
            .file_name()
            .into_string()
            .map_err(|_| Error::ImportUndoUnavailable)?;
        let path = e.path();
        let kind = e.file_type().at(&path)?;
        let inner = paths::join(rel, &name);
        if kind.is_dir() {
            collect(&path, &inner, pages, parts)?;
        } else if !kind.is_file() || name.ends_with(".age") {
            return Err(Error::ImportUndoUnavailable);
        } else if !generated(dir, rel, &name, pages)? {
            parts.insert(inner, version(&path)?);
        }
    }
    Ok(())
}

fn generated(dir: &Path, rel: &str, name: &str, pages: &HashSet<String>) -> Result<bool> {
    let path = dir.join(name);
    if rel.is_empty() {
        if let Some(page) = name.strip_suffix(".svg").filter(|p| pages.contains(*p)) {
            // Page thumbnails can be regenerated by page_svg. A drawing
            // under assets/ or an unrelated SVG is never a thumbnail.
            let bytes = fs::read(&path).at(&path)?;
            return Ok(dir.join(format!("{page}.inkj")).is_file()
                && bytes.starts_with(b"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\""));
        }
        if let Some(page) = name
            .strip_suffix(files::TEXT_SUFFIX)
            .filter(|p| pages.contains(*p))
        {
            // Corrections are user data in this otherwise generated file.
            return Ok(dir.join(format!("{page}.inkj")).is_file()
                && files::read_text(&path)?.is_some_and(|t| t.fixes.is_empty()));
        }
    }
    if rel == "assets"
        && let Some(base) = name.strip_suffix(files::OCR_SUFFIX)
    {
        return Ok(dir.join(base).is_file() && files::read_ocr(&path)?.is_some());
    }
    Ok(false)
}

/// Preserve both versions when late external writes and ORG-05 edits
/// coincide. Core document writes replace files, so the linked inode stays
/// with its external writer. Never follow a symlink.
pub(super) fn preserve(from: &Path, to: &Path) -> Result<()> {
    let meta = from.symlink_metadata().at(from)?;
    if meta.is_file() {
        return fs::hard_link(from, to).at(from);
    }
    if !meta.is_dir() {
        return Err(Error::ImportUndoUnavailable);
    }
    fs::create_dir(to).at(to)?;
    for e in fs::read_dir(from).at(from)? {
        let e = e.at(from)?;
        preserve(&e.path(), &to.join(e.file_name()))?;
    }
    Ok(())
}
