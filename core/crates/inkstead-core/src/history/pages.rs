// SPDX-License-Identifier: GPL-3.0-or-later

//! Version history of notebook pages (ORG-12).
//!
//! Each page keeps its own versions, like a note: the text of a version is
//! the page's `.inkj` file, so a restore brings back the same stroke ids
//! and points. A notebook's timeline is the versions of all its pages,
//! newest first. The ink of a PDF is a notebook too (see
//! [`crate::document`]), so its pages keep versions the same way.
//!
//! An open page saves a version when it is first opened (or, when it was
//! empty, with its first saved edit), after 10 minutes of editing, before more than [`super::LARGE_ERASE`] strokes are erased
//! at once, around a restore, and when the app closes the notebook
//! ([`Notebook::checkpoint_pages`]).

use std::collections::{HashMap, HashSet};
use std::fs;
use std::sync::{Arc, Weak};

use ulid::Ulid;

use super::{NoteVersion, VersionReason, checked_text, list_doc_id, name_in, versions_in};
use crate::crdt::log::CrdtLog;
use crate::doc::notebook::Notebook;
use crate::doc::page::{Page, page_doc_id};
use crate::edit::PageEditor;
use crate::error::{Error, Result};
use crate::ids::{PageId, StrokeId};
use crate::ink::inkj::InkjFile;
use crate::ink::{Color, Stroke};
use crate::objects::{ObjectJson, id_of};
use crate::util::now_ms;

/// Strokes added or changed in a version, when changes are shown.
const ADDED: (u8, u8, u8) = (0x2E, 0x9E, 0x4F);
/// Strokes removed in a version, drawn back in this color.
const REMOVED: (u8, u8, u8) = (0xD6, 0x3B, 0x3B);

/// One saved version of a page, or of the annotations of a document.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PageVersion {
    /// The page; `None` for the annotations of a PDF or EPUB.
    pub page_id: Option<PageId>,
    /// Where the page is: its position among the notebook's pages, or the
    /// PDF page for a document's ink, from 0. `None` for annotations.
    pub page: Option<u32>,
    pub version: NoteVersion,
}

/// Newest first; versions saved at the same moment by id.
pub(crate) fn sort_newest_first(list: &mut [PageVersion]) {
    list.sort_by(|a, b| {
        (b.version.time_ms, &b.version.id).cmp(&(a.version.time_ms, &a.version.id))
    });
}

fn lock<T>(m: &std::sync::Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

fn tint(stroke: &mut Stroke, (r, g, b): (u8, u8, u8)) {
    // Keep the stroke's own alpha, so a highlighter stays see-through.
    let alpha = stroke
        .style
        .color
        .as_str()
        .get(7..9)
        .and_then(|a| u8::from_str_radix(a, 16).ok())
        .unwrap_or(0xFF);
    stroke.style.color = Color::rgba(r, g, b, alpha);
    stroke.style.color_p3 = None;
}

/// Colors what changed against `before`: strokes that are new or changed
/// green, and strokes that were removed come back red.
fn mark_changes(file: &mut InkjFile, before: &[Stroke]) {
    let old: HashMap<&StrokeId, &Stroke> = before.iter().map(|s| (&s.id, s)).collect();
    for stroke in &mut file.strokes {
        if old.get(&stroke.id).is_none_or(|o| *o != stroke) {
            tint(stroke, ADDED);
        }
    }
    let kept: HashSet<&StrokeId> = file.strokes.iter().map(|s| &s.id).collect();
    let removed: Vec<Stroke> = before
        .iter()
        .filter(|s| !kept.contains(&s.id))
        .cloned()
        .map(|mut s| {
            tint(&mut s, REMOVED);
            s
        })
        .collect();
    file.strokes.extend(removed);
}

/// The strokes to change from `now` to `then`: those that differ or exist
/// on one side only. Unchanged strokes are left out, so a restore of a
/// large page touches only what changed.
fn stroke_diff(now: &[Stroke], then: &[Stroke]) -> (Vec<Stroke>, Vec<Stroke>) {
    let a: HashMap<&StrokeId, &Stroke> = now.iter().map(|s| (&s.id, s)).collect();
    let b: HashMap<&StrokeId, &Stroke> = then.iter().map(|s| (&s.id, s)).collect();
    let from = now
        .iter()
        .filter(|s| b.get(&s.id) != Some(s))
        .cloned()
        .collect();
    let to = then
        .iter()
        .filter(|s| a.get(&s.id) != Some(s))
        .cloned()
        .collect();
    (from, to)
}

fn object_diff(now: &[ObjectJson], then: &[ObjectJson]) -> (Vec<ObjectJson>, Vec<ObjectJson>) {
    let a: HashMap<&str, &ObjectJson> = now.iter().filter_map(|o| Some((id_of(o)?, o))).collect();
    let b: HashMap<&str, &ObjectJson> = then.iter().filter_map(|o| Some((id_of(o)?, o))).collect();
    let differs = |o: &ObjectJson, other: &HashMap<&str, &ObjectJson>| {
        id_of(o).is_some_and(|id| other.get(id) != Some(&o))
    };
    (
        now.iter().filter(|o| differs(o, &b)).cloned().collect(),
        then.iter().filter(|o| differs(o, &a)).cloned().collect(),
    )
}

impl Notebook {
    /// The version list of a page that is not deleted.
    fn page_list(&self, id: &PageId) -> Result<String> {
        self.live_entry(id)?;
        list_doc_id(&page_doc_id(id)).ok_or_else(|| Error::NotFound(format!("page {id}")))
    }

    fn page_version_file(&self, id: &PageId, list: &str, version: &str) -> Result<InkjFile> {
        let text = checked_text(&self.log, list, version)?;
        InkjFile::parse(text.as_bytes(), &self.page_path(id))
    }

    /// The saved versions of every page that is not deleted, newest first.
    pub fn page_versions(&self) -> Result<Vec<PageVersion>> {
        let mut out = Vec::new();
        for page in self.page_summaries() {
            let Some(list) = list_doc_id(&page_doc_id(&page.id)) else {
                continue;
            };
            for version in versions_in(&self.log, &list)? {
                out.push(PageVersion {
                    page_id: Some(page.id.clone()),
                    page: Some(page.index),
                    version,
                });
            }
        }
        sort_newest_first(&mut out);
        Ok(out)
    }

    /// The SVG of a page as it was in `version`, its visible layers only.
    /// With `changes`, strokes added or changed since the version before
    /// are green and removed ones red.
    pub(crate) fn page_version_svg(
        &self,
        id: &PageId,
        version: &str,
        changes: bool,
    ) -> Result<String> {
        let list = self.page_list(id)?;
        let mut file = self.page_version_file(id, &list, version)?;
        if changes {
            let versions = versions_in(&self.log, &list)?;
            let at = versions
                .iter()
                .position(|v| v.id == version)
                .ok_or_else(|| Error::NotFound(format!("version {version}")))?;
            if let Some(older) = versions.get(at + 1) {
                let before = self.page_version_file(id, &list, &older.id)?;
                mark_changes(&mut file, &before.strokes);
            }
        }
        let (_, entry) = self.live_entry(id)?;
        // A page of its own, in a log that is never written.
        let scratch = std::env::temp_dir().join(format!("inkstead-version-{}", Ulid::generate()));
        let log = Arc::new(CrdtLog::new(scratch.clone(), self.log.device().clone()));
        let page = Page::create_from(log, &file, scratch.join("page.inkj"));
        let _ = fs::remove_dir_all(&scratch);
        let mut editor = PageEditor::new(
            page?,
            entry.template.as_deref().unwrap_or(""),
            self.is_rtl(),
        );
        editor.set_layers(self.layer_states(id));
        editor.set_paper_color(crate::paper::color_of(&entry));
        editor.set_rotation(crate::turn::rotation_of(&entry));
        Ok(editor.svg())
    }

    /// A PNG of a page as it was in `version`, `scale` pixels per pt. See
    /// [`Notebook::page_version_svg`] for `changes`.
    pub fn page_version_png(
        &self,
        id: &PageId,
        version: &str,
        scale: f32,
        changes: bool,
    ) -> Result<Vec<u8>> {
        self.version_png(id, version, scale, changes, None)
    }

    /// [`Notebook::page_version_png`] with a picture (a PDF page,
    /// `(png, width, height)` in pt) laid over the paper.
    pub(crate) fn version_png(
        &self,
        id: &PageId,
        version: &str,
        scale: f32,
        changes: bool,
        background: Option<(&[u8], f64, f64)>,
    ) -> Result<Vec<u8>> {
        let svg = self.page_version_svg(id, version, changes)?;
        let png = crate::render::svg_to_png_on(&svg, scale, Some(&self.dir()), background);
        if png.is_empty() {
            return Err(Error::InvalidArgument(
                "the page is too large to draw at this scale".into(),
            ));
        }
        Ok(png)
    }

    /// Makes a page what it was in `version`: the same strokes, with the
    /// same ids and points, and the same objects. The change is a normal
    /// edit: it syncs, merges with edits made elsewhere, and Undo in the
    /// page's editor takes it back. The page as it was is saved as a
    /// version first. An app with the page open gets the change from
    /// `take_remote_change`.
    pub fn restore_page_version(&self, id: &PageId, version: &str) -> Result<()> {
        let list = self.page_list(id)?;
        let old = self.page_version_file(id, &list, version)?;
        let from_ms = versions_in(&self.log, &list)?
            .into_iter()
            .find(|v| v.id == version)
            .map(|v| v.time_ms);
        let editor = self.open_editor(id)?;
        let mut ed = lock(&editor);
        ed.check_unlocked()?;
        let now = ed.page().to_inkj();
        let (from, to) = stroke_diff(&now.strokes, &old.strokes);
        let (obj_from, obj_to) = object_diff(&now.objects, &old.objects);
        let same_size = now.page.width == old.page.width && now.page.height == old.page.height;
        if from.is_empty() && to.is_empty() && obj_from.is_empty() && obj_to.is_empty() && same_size
        {
            return Ok(());
        }
        let doc = page_doc_id(id);
        let history = ed.history().cloned();
        if let Some(h) = &history {
            h.checkpoint(&doc, &now.to_json(), VersionReason::BeforeChange)?;
        }
        let change = ed.commit_all(from, to, obj_from, obj_to);
        ed.page()
            .set_size_if_changed(old.page.width, old.page.height);
        ed.push_external(change);
        ed.save()?;
        if let Some(h) = &history {
            let json = ed.page().to_inkj().to_json();
            h.write(&list, &json, VersionReason::Restored, from_ms, now_ms())?;
        }
        Ok(())
    }

    /// Names a version of a page ("Before the exam"), or clears its name
    /// with an empty one. Named versions are never pruned.
    pub fn name_page_version(&self, id: &PageId, version: &str, name: &str) -> Result<()> {
        name_in(&self.log, &self.page_list(id)?, version, name)
    }

    /// Saves a version of every page changed since its newest version. The
    /// apps call it when a notebook (or a PDF with ink) is closed. True when
    /// a version was saved.
    pub fn checkpoint_pages(&self) -> Result<bool> {
        let Some(history) = self.history.clone() else {
            return Ok(false);
        };
        let open: Vec<(PageId, Arc<std::sync::Mutex<PageEditor>>)> = lock(&self.editors)
            .iter()
            .filter_map(|(id, e)| Some((id.clone(), Weak::upgrade(e)?)))
            .collect();
        let mut saved = false;
        let mut done = HashSet::new();
        for (id, editor) in open {
            let ed = lock(&editor);
            ed.save()?;
            done.insert(id.clone());
            if !ed.keeps_versions(&history) {
                continue;
            }
            let json = ed.page().to_inkj().to_json();
            saved |= history.checkpoint(&page_doc_id(&id), &json, VersionReason::Edited)?;
        }
        // Pages whose editor is already gone but whose last edits have no
        // version yet.
        for page in self.page_summaries() {
            let doc = page_doc_id(&page.id);
            if done.contains(&page.id) || !history.is_dirty(&doc) {
                continue;
            }
            let file = self.open_page(&page.id)?.to_inkj();
            saved |= history.checkpoint(&doc, &file.to_json(), VersionReason::Edited)?;
        }
        Ok(saved)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::edit::tests::{horizontal as line, pen};
    use crate::library::Library;

    fn setup() -> (
        tempfile::TempDir,
        Library,
        Arc<std::sync::Mutex<Notebook>>,
        PageId,
    ) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Biology").unwrap();
        let id = crate::ids::NotebookId::parse(&summary.id).unwrap();
        let book = lib.open_notebook_shared(&id).unwrap();
        let page = lock(&book).page_summaries()[0].id.clone();
        (dir, lib, book, page)
    }

    #[test]
    fn the_first_edit_saves_the_first_version() {
        let (_dir, _lib, book, page) = setup();
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        // An empty page gets no version just for being opened, saved or
        // closed.
        lock(&editor).save().unwrap();
        assert!(!nb.checkpoint_pages().unwrap());
        assert!(nb.page_versions().unwrap().is_empty());
        {
            let mut ed = lock(&editor);
            ed.add_stroke(pen(), line(100.0)).unwrap();
            ed.save().unwrap();
        }
        let versions = nb.page_versions().unwrap();
        assert_eq!(versions.len(), 1);
        assert_eq!(versions[0].page_id.as_ref(), Some(&page));
        assert_eq!(versions[0].page, Some(0));
        assert_eq!(versions[0].version.reason, VersionReason::First);
        drop(editor);
        nb.open_editor(&page).unwrap();
        assert_eq!(nb.page_versions().unwrap().len(), 1);
    }

    #[test]
    fn restore_brings_back_the_same_strokes() {
        let (_dir, _lib, book, page) = setup();
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        let kept = {
            let mut ed = lock(&editor);
            let a = ed.add_stroke(pen(), line(100.0)).unwrap();
            ed.add_stroke(pen(), line(140.0)).unwrap();
            ed.save().unwrap();
            a.id
        };
        // The first save already saved this state.
        assert!(!nb.checkpoint_pages().unwrap());
        let then = lock(&editor).page().strokes();
        let v = nb.page_versions().unwrap()[0].version.id.clone();
        {
            let mut ed = lock(&editor);
            let ids: Vec<StrokeId> = ed.strokes().into_iter().map(|s| s.id).collect();
            ed.delete(&ids);
            ed.add_stroke(pen(), line(300.0)).unwrap();
            ed.save().unwrap();
        }
        nb.restore_page_version(&page, &v).unwrap();
        let ed = lock(&editor);
        assert_eq!(ed.page().strokes(), then);
        assert!(ed.page().stroke(&kept).is_some());
        assert!(ed.has_remote_change());
        let versions = nb.page_versions().unwrap();
        assert_eq!(versions[0].version.reason, VersionReason::Restored);
        assert_eq!(versions[1].version.reason, VersionReason::BeforeChange);
        drop(ed);
        // Undo takes the restore back.
        let mut ed = lock(&editor);
        ed.undo();
        assert_eq!(ed.page().strokes().len(), 1);
    }

    #[test]
    fn a_large_erase_saves_the_page_first() {
        let (_dir, _lib, book, page) = setup();
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        let mut ed = lock(&editor);
        for i in 0..(crate::history::LARGE_ERASE + 1) {
            ed.add_stroke(pen(), line(10.0 + i as f64)).unwrap();
        }
        ed.save().unwrap();
        ed.add_stroke(pen(), line(400.0)).unwrap();
        let ids: Vec<StrokeId> = ed.strokes().into_iter().map(|s| s.id).collect();
        ed.delete(&ids);
        drop(ed);
        let versions = nb.page_versions().unwrap();
        assert_eq!(versions[0].version.reason, VersionReason::BeforeChange);
        let list = list_doc_id(&page_doc_id(&page)).unwrap();
        let file = nb
            .page_version_file(&page, &list, &versions[0].version.id)
            .unwrap();
        assert_eq!(file.strokes.len(), crate::history::LARGE_ERASE + 2);
    }

    #[test]
    fn previews_show_the_changes() {
        let (_dir, _lib, book, page) = setup();
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        let s = {
            let mut ed = lock(&editor);
            let s = ed.add_stroke(pen(), line(100.0)).unwrap();
            ed.save().unwrap();
            s
        };
        nb.checkpoint_pages().unwrap();
        {
            let mut ed = lock(&editor);
            ed.delete(&[s.id]);
            ed.add_stroke(pen(), line(200.0)).unwrap();
            ed.save().unwrap();
        }
        nb.checkpoint_pages().unwrap();
        let v = nb.page_versions().unwrap()[0].version.id.clone();
        let plain = nb.page_version_svg(&page, &v, false).unwrap();
        assert!(!plain.contains("#2E9E4F") && !plain.to_uppercase().contains("2E9E4F"));
        let marked = nb.page_version_svg(&page, &v, true).unwrap().to_uppercase();
        assert!(marked.contains("2E9E4F"), "added stroke is green");
        assert!(marked.contains("D63B3B"), "removed stroke is red");
        let png = nb.page_version_png(&page, &v, 0.5, true).unwrap();
        assert!(png.starts_with(b"\x89PNG"));
    }

    #[test]
    fn the_pdf_page_shows_under_the_ink() {
        let (_dir, _lib, book, page) = setup();
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        lock(&editor).add_stroke(pen(), line(100.0)).unwrap();
        nb.checkpoint_pages().unwrap();
        let v = nb.page_versions().unwrap()[0].version.id.clone();
        let red = crate::render::svg_to_png(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"><rect width=\"10\" height=\"10\" fill=\"#FF0000\"/></svg>",
            1.0,
        );
        let plain = nb.version_png(&page, &v, 0.25, false, None).unwrap();
        let on = nb
            .version_png(&page, &v, 0.25, false, Some((&red, 100.0, 100.0)))
            .unwrap();
        assert_ne!(plain, on, "the picture shows on the page");
    }

    #[test]
    fn names_and_deleted_pages() {
        let (_dir, lib, book, page) = setup();
        let nb = lock(&book);
        let editor = nb.open_editor(&page).unwrap();
        lock(&editor).add_stroke(pen(), line(100.0)).unwrap();
        nb.checkpoint_pages().unwrap();
        let v = nb.page_versions().unwrap()[0].version.id.clone();
        nb.name_page_version(&page, &v, " Before the exam ")
            .unwrap();
        assert_eq!(
            nb.page_versions().unwrap()[0].version.name.as_deref(),
            Some("Before the exam")
        );
        assert!(nb.restore_page_version(&page, "v-NOPE").is_err());
        drop(nb);
        drop(lib);
    }
}
