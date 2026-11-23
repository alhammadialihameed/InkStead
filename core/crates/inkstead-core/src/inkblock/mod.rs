// SPDX-License-Identifier: GPL-3.0-or-later

//! Handwriting blocks in Markdown notes (MD-18, ink side). A block is a
//! standalone page in `_ink/` next to the note: `_ink/<note>-<6 chars>.inkj`
//! with its CRDT document `page:<id>`, and the `.svg` drawn from it, which
//! the note embeds (`![[_ink/<note>-abc123.svg]]`). The `.svg` is rewritten
//! whenever the page is saved; the apps save 1 s after the last stroke.
//!
//! The `.inkj` is a library item of its own kind ([`ItemKind::InkBlock`]),
//! synced as a CRDT document like a notebook page and hidden in listings.
//! The `.svg` is a normal file. Both follow the note when it is renamed.

use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, Weak};

use serde_json::{Value, json};

use crate::doc::page::{Page, page_doc_id};
use crate::edit::PageEditor;
use crate::error::{Error, Result};
use crate::ids::PageId;
use crate::ink::inkj::InkjFile;
use crate::library::Library;
use crate::manifest::Tree;
use crate::paths;
use crate::tree::ItemKind;

/// The folder of the blocks, next to the note.
pub const DIR: &str = "_ink";
/// The `.inkj` header field with the block's paper.
const BACKGROUND: &str = "background";

/// A new block, for the Markdown editor.
#[derive(Clone, Debug, PartialEq)]
pub struct InkBlockInfo {
    /// Item paths.
    pub svg_path: String,
    pub inkj_path: String,
    /// The line to insert in the note.
    pub embed: String,
    pub width: f64,
    pub height: f64,
}

type Editors = Mutex<HashMap<PathBuf, Weak<Mutex<PageEditor>>>>;

/// Open block editors by `.inkj` file, so opening a block twice shares
/// one editor.
fn editors() -> &'static Editors {
    static OPEN: std::sync::OnceLock<Editors> = std::sync::OnceLock::new();
    OPEN.get_or_init(Editors::default)
}

fn lock<T>(m: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

fn short_id() -> String {
    let u = ulid::Ulid::generate().to_string().to_ascii_lowercase();
    u[u.len() - 6..].to_owned()
}

fn background_of(page: &Page) -> String {
    page.to_inkj()
        .extra
        .get(BACKGROUND)
        .and_then(Value::as_str)
        .map(str::to_owned)
        .unwrap_or_else(|| "blank".into())
}

/// The `.svg` next to an `.inkj`.
pub fn svg_of(inkj: &str) -> String {
    format!("{}.svg", inkj.strip_suffix(".inkj").unwrap_or(inkj))
}

/// The page id of a block from its file, or from the manifest when the
/// file has not been written yet.
fn page_id_of(lib: &Library, rel: &str, abs: &Path) -> Result<PageId> {
    if let Ok(bytes) = std::fs::read(abs) {
        return Ok(InkjFile::parse(&bytes, abs)?.page.id);
    }
    let tree = lib.tree();
    tree.id_at(rel)
        .and_then(|id| tree.entry(id))
        .and_then(|e| e.notebook.as_deref())
        .and_then(|d| d.strip_prefix("page:"))
        .and_then(|p| PageId::parse(p).ok())
        .ok_or_else(|| Error::NotFound(format!("handwriting block {rel}")))
}

fn uses_markdown_links(root: &Path) -> bool {
    std::fs::read(root.join(".obsidian").join("app.json"))
        .ok()
        .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
        .and_then(|v| v.get("useMarkdownLinks").and_then(Value::as_bool))
        .unwrap_or(false)
}

impl Library {
    /// Creates a handwriting block for the note at `note_path`: the page,
    /// its SVG, and the embed line to insert.
    pub fn create_ink_block(
        &self,
        note_path: &str,
        width: f64,
        height: f64,
        background: &str,
    ) -> Result<InkBlockInfo> {
        let note = paths::normalize(note_path)?;
        let Some(stem) = paths::name(&note).strip_suffix(".md") else {
            return Err(Error::InvalidArgument(format!("{note_path} is not a note")));
        };
        if !(width.is_finite() && height.is_finite() && width >= 20.0 && height >= 20.0) {
            return Err(Error::InvalidArgument(
                "a block is at least 20 x 20 pt".into(),
            ));
        }
        let folder = paths::parent(&note).to_owned();
        let dir_rel = paths::join(&folder, DIR);
        if !paths::fs_path(self.root(), &dir_rel).is_dir() {
            let made = self.create_folder(&folder, DIR)?;
            if made.path != dir_rel {
                return Err(Error::InvalidArgument(format!(
                    "{dir_rel} could not be made"
                )));
            }
        }
        let stem = crate::util::safe_file_stem(stem);
        let (inkj_rel, svg_rel) = loop {
            let name = format!("{stem}-{}", short_id());
            let inkj = paths::join(&dir_rel, &format!("{name}.inkj"));
            if !paths::fs_path(self.root(), &inkj).exists() {
                break (inkj.clone(), svg_of(&inkj));
            }
        };
        let id = PageId::generate();
        let abs = paths::fs_path(self.root(), &inkj_rel);
        let mut file = InkjFile::new(id.clone(), Some(width), Some(height));
        file.extra.insert(BACKGROUND.into(), json!(background));
        let page = Page::create_from(Arc::clone(self.log()), &file, abs.clone())?;
        let editor = PageEditor::new(page, background, false);
        editor.save()?;
        {
            let _guard = self.lock_tree();
            self.register_new(&svg_rel, ItemKind::File, None)?;
            self.register_new(&inkj_rel, ItemKind::InkBlock, Some(&page_doc_id(&id)))?;
        }
        let editor = Arc::new(Mutex::new(editor));
        lock(editors()).insert(abs, Arc::downgrade(&editor));
        // Kept open by the caller through `open_ink_block`; dropping it here
        // is fine, the files are written.
        drop(editor);
        self.index_refresh(&[svg_rel.as_str()]);
        self.notify(crate::library::ChangeKind::Tree, None);
        let link = paths::join(DIR, paths::name(&svg_rel));
        let embed = if uses_markdown_links(self.root()) {
            format!("![]({})", link.replace(' ', "%20"))
        } else {
            format!("![[{link}]]")
        };
        Ok(InkBlockInfo {
            svg_path: svg_rel,
            inkj_path: inkj_rel,
            embed,
            width,
            height,
        })
    }

    /// Opens a block for drawing. `save()` on it also rewrites the `.svg`.
    pub fn open_ink_block(&self, inkj_path: &str) -> Result<Arc<Mutex<PageEditor>>> {
        let rel = paths::normalize(inkj_path)?;
        if !rel.ends_with(".inkj") {
            return Err(Error::InvalidArgument(format!(
                "{inkj_path} is not an .inkj file"
            )));
        }
        let abs = paths::fs_path(self.root(), &rel);
        if let Some(e) = lock(editors()).get(&abs).and_then(Weak::upgrade) {
            return Ok(e);
        }
        let id = page_id_of(self, &rel, &abs)?;
        let page = Page::open(Arc::clone(self.log()), id, abs.clone())?;
        let background = background_of(&page);
        let editor = Arc::new(Mutex::new(PageEditor::new(page, &background, false)));
        lock(editors()).insert(abs, Arc::downgrade(&editor));
        Ok(editor)
    }

    /// Resizes a block (the resize handle, or growing near the bottom).
    pub fn set_ink_block_size(&self, inkj_path: &str, width: f64, height: f64) -> Result<()> {
        if !(width.is_finite() && height.is_finite() && width >= 20.0 && height >= 20.0) {
            return Err(Error::InvalidArgument(
                "a block is at least 20 x 20 pt".into(),
            ));
        }
        let editor = self.open_ink_block(inkj_path)?;
        let ed = lock(&editor);
        ed.page().set_size(Some(width), Some(height));
        ed.save()
    }

    /// A block's `.inkj` changed outside Inkstead (or arrived without a
    /// document): its strokes go into the page document.
    pub(crate) fn import_ink_block(&self, abs: &Path, bytes: &[u8]) -> Result<bool> {
        let file = InkjFile::parse(bytes, abs)?;
        if lock(editors()).get(abs).and_then(Weak::upgrade).is_some() {
            return Ok(false);
        }
        let page = Page::open(
            Arc::clone(self.log()),
            file.page.id.clone(),
            abs.to_path_buf(),
        )?;
        page.apply_diff(&page.strokes(), &file.strokes);
        let editor = PageEditor::new(page, &background_of_file(&file), false);
        editor.save()?;
        Ok(true)
    }

    /// Writes a block's `.inkj` and `.svg` from its document (a new item
    /// from another device). False when the document has not arrived.
    pub(crate) fn write_ink_block(&self, doc: Option<&str>, target: &Path) -> Result<bool> {
        let Some(id) = doc
            .and_then(|d| d.strip_prefix("page:"))
            .and_then(|p| PageId::parse(p).ok())
        else {
            return Ok(false);
        };
        if !self.log().has_doc(&page_doc_id(&id))? {
            return Ok(false);
        }
        if let Some(parent) = target.parent() {
            std::fs::create_dir_all(parent).map_err(|e| Error::Io {
                path: parent.to_owned(),
                source: e,
            })?;
        }
        let page = Page::open(Arc::clone(self.log()), id, target.to_path_buf())?;
        let background = background_of(&page);
        PageEditor::new(page, &background, false).save()?;
        Ok(true)
    }

    /// Sync: an update for a block's page document. Returns the item path
    /// when the update was for a block.
    pub(crate) fn route_ink_block(
        &self,
        tree: &Tree,
        doc: &str,
        data: &[u8],
    ) -> Result<Option<String>> {
        let Some(page) = doc.strip_prefix("page:") else {
            return Ok(None);
        };
        let Some((rel, _)) = tree
            .paths
            .iter()
            .filter_map(|(id, p)| Some((p, tree.entry(id)?)))
            .find(|(_, e)| e.kind == ItemKind::InkBlock && e.notebook.as_deref() == Some(doc))
        else {
            return Ok(None);
        };
        let abs = paths::fs_path(self.root(), rel);
        if let Some(editor) = lock(editors()).get(&abs).and_then(Weak::upgrade) {
            lock(&editor).queue_remote(data.to_vec());
            return Ok(Some(rel.clone()));
        }
        let _ = page;
        self.write_ink_block(Some(doc), &abs)?;
        Ok(Some(rel.clone()))
    }

    /// The blocks of a note being renamed follow it: `_ink/<old>-xxxxxx.*`
    /// becomes `_ink/<new>-xxxxxx.*`, and the embeds are updated with the
    /// other links. Called with the tree lock held.
    pub(crate) fn follow_ink_blocks(&self, old_note: &str, new_note: &str) -> Result<()> {
        let (Some(old_stem), Some(new_stem)) = (
            paths::name(old_note).strip_suffix(".md"),
            paths::name(new_note).strip_suffix(".md"),
        ) else {
            return Ok(());
        };
        if old_stem == new_stem || paths::parent(old_note) != paths::parent(new_note) {
            return Ok(());
        }
        let old_stem = crate::util::safe_file_stem(old_stem);
        let new_stem = crate::util::safe_file_stem(new_stem);
        let dir_rel = paths::join(paths::parent(new_note), DIR);
        let dir = paths::fs_path(self.root(), &dir_rel);
        let Ok(entries) = std::fs::read_dir(&dir) else {
            return Ok(());
        };
        let prefix = format!("{old_stem}-");
        let mut moves = Vec::new();
        for e in entries.filter_map(|e| e.ok()) {
            let name = e.file_name().to_string_lossy().into_owned();
            let Some(rest) = name.strip_prefix(&prefix) else {
                continue;
            };
            let Some((code, ext)) = rest.split_once('.') else {
                continue;
            };
            if code.len() != 6 || !matches!(ext, "inkj" | "svg") {
                continue;
            }
            moves.push((
                paths::join(&dir_rel, &name),
                paths::join(&dir_rel, &format!("{new_stem}-{code}.{ext}")),
            ));
        }
        for (from, to) in moves {
            if paths::fs_path(self.root(), &to).exists() {
                continue;
            }
            let item = self.item(&from)?;
            self.relocate(&item, &to, None)?;
            let old_abs = paths::fs_path(self.root(), &from);
            let new_abs = paths::fs_path(self.root(), &to);
            let mut open = lock(editors());
            if let Some(editor) = open.remove(&old_abs) {
                if let Some(e) = editor.upgrade() {
                    lock(&e).page().relocate(new_abs.clone());
                }
                open.insert(new_abs, editor);
            }
        }
        Ok(())
    }
}

/// The summary of a handwriting block's page, as a one-page notebook
/// would report it.
pub fn block_summary(editor: &PageEditor) -> crate::doc::notebook::PageSummary {
    let page = editor.page();
    let modified_ms = std::fs::metadata(page.path())
        .ok()
        .and_then(|m| m.modified().ok())
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
        .map_or(0, |d| d.as_millis() as i64);
    crate::doc::notebook::PageSummary {
        id: page.id().clone(),
        index: 0,
        template: editor.template().to_owned(),
        width: page.width().unwrap_or(0.0),
        height: page.height().unwrap_or(0.0),
        bookmarked: false,
        modified_ms,
        kind: "paper".to_owned(),
        locked: editor.is_locked(),
        planner_date: None,
        rotation: 0,
    }
}

fn background_of_file(file: &InkjFile) -> String {
    file.extra
        .get(BACKGROUND)
        .and_then(Value::as_str)
        .unwrap_or("blank")
        .to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::OpenOptions;

    fn lib() -> (tempfile::TempDir, Arc<Library>) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open_shared(dir.path(), OpenOptions::default()).unwrap();
        (dir, lib)
    }

    #[test]
    fn create_edit_and_resize_a_block() {
        let (dir, lib) = lib();
        lib.create_folder("", "Biology").unwrap();
        lib.create_note("Biology", "Cells").unwrap();
        let info = lib
            .create_ink_block("Biology/Cells.md", 600.0, 200.0, "grid")
            .unwrap();
        assert!(info.inkj_path.starts_with("Biology/_ink/Cells-"));
        assert_eq!(info.svg_path, svg_of(&info.inkj_path));
        assert!(info.embed.starts_with("![[_ink/Cells-") && info.embed.ends_with(".svg]]"));
        assert!(dir.path().join(&info.svg_path).is_file());
        // Listings hide the .inkj and show the .svg.
        let names: Vec<String> = lib
            .list_folder("Biology/_ink", Default::default())
            .unwrap()
            .into_iter()
            .map(|i| i.name)
            .collect();
        assert_eq!(names.len(), 1, "{names:?}");
        assert!(names[0].ends_with(".svg"));
        let editor = lib.open_ink_block(&info.inkj_path).unwrap();
        {
            let mut ed = editor.lock().unwrap();
            assert_eq!(ed.template(), "grid");
            ed.add_stroke(
                crate::edit::tests::pen(),
                crate::edit::tests::horizontal(50.0),
            )
            .unwrap();
            ed.save().unwrap();
        }
        let svg = std::fs::read_to_string(dir.path().join(&info.svg_path)).unwrap();
        assert!(svg.contains("<path"), "{svg}");
        lib.set_ink_block_size(&info.inkj_path, 600.0, 320.0)
            .unwrap();
        let file = std::fs::read(dir.path().join(&info.inkj_path)).unwrap();
        let file = InkjFile::parse(&file, Path::new("x.inkj")).unwrap();
        assert_eq!(file.page.height, Some(320.0));
        assert_eq!(file.strokes.len(), 1);
        drop(editor);
        // Reopened from disk.
        let again = lib.open_ink_block(&info.inkj_path).unwrap();
        assert_eq!(again.lock().unwrap().strokes().len(), 1);
    }

    #[test]
    fn blocks_follow_a_note_rename() {
        let (dir, lib) = lib();
        lib.create_note("", "Cells").unwrap();
        let info = lib
            .create_ink_block("Cells.md", 400.0, 200.0, "blank")
            .unwrap();
        {
            let note = lib.open_note("Cells.md").unwrap();
            note.set_text(&format!("# Cells\n\n{}\n", info.embed));
            note.save().unwrap();
        }
        let code = &info.inkj_path["_ink/Cells-".len().."_ink/Cells-".len() + 6];
        lib.rename_item("Cells.md", "Mitosis").unwrap();
        let inkj = format!("_ink/Mitosis-{code}.inkj");
        assert!(dir.path().join(&inkj).is_file());
        assert!(dir.path().join(svg_of(&inkj)).is_file());
        assert!(!dir.path().join(&info.inkj_path).exists());
        let text = std::fs::read_to_string(dir.path().join("Mitosis.md")).unwrap();
        assert!(text.contains(&format!("_ink/Mitosis-{code}.svg")), "{text}");
        let editor = lib.open_ink_block(&inkj).unwrap();
        assert_eq!(editor.lock().unwrap().page().width(), Some(400.0));
    }

    #[test]
    fn a_block_syncs_to_another_device() {
        let (a_dir, a) = lib();
        a.create_note("", "Cells").unwrap();
        let info = a
            .create_ink_block("Cells.md", 400.0, 200.0, "lined")
            .unwrap();
        {
            let editor = a.open_ink_block(&info.inkj_path).unwrap();
            let mut ed = editor.lock().unwrap();
            ed.add_stroke(
                crate::edit::tests::pen(),
                crate::edit::tests::horizontal(40.0),
            )
            .unwrap();
            ed.save().unwrap();
        }
        // A second device gets every document of the first.
        let (b_dir, b) = lib();
        let updates: Vec<(String, Vec<u8>)> = a
            .log()
            .doc_ids()
            .unwrap()
            .into_iter()
            .filter_map(|d| {
                let u = crate::crdt::stored_state(a.log(), &d).ok()??;
                Some((d, u))
            })
            .collect();
        b.apply_remote_batch(&updates).unwrap();
        assert!(
            b_dir.path().join(&info.inkj_path).is_file(),
            "the block was written"
        );
        let editor = b.open_ink_block(&info.inkj_path).unwrap();
        assert_eq!(editor.lock().unwrap().strokes().len(), 1);
        let _ = a_dir;
    }
}
