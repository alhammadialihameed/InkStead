// SPDX-License-Identifier: GPL-3.0-or-later

//! Version history of a PDF or EPUB (ORG-12): its annotations and the ink
//! on its pages.
//!
//! A version of the annotations is a JSON snapshot of the annotation
//! document (highlights and notes, bookmarks, excerpts, the free text and
//! section text, form values; not the reading positions), kept in
//! `hist:ann-<item id>`. The ink pages keep versions like any notebook page
//! (see [`crate::history::pages`]). The timeline shows both, newest first.

use std::collections::{BTreeMap, HashMap};

use serde::{Deserialize, Serialize};

use super::{Document, ink_notebook_id, lock, page_of_ink_id};
use crate::docann::{AnnDoc, AnnKind, Annotation, Bookmark, Excerpt, ann_doc_id};
use crate::error::{Error, Result};
use crate::history::pages::sort_newest_first;
use crate::history::{
    DiffSpan, PageVersion, VersionReason, checked_text, list_doc_id, name_in, versions_in,
    word_diff,
};
use crate::ids::{ItemId, PageId};
use crate::util::now_ms;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
struct Snapshot {
    #[serde(default)]
    annotations: Vec<AnnJson>,
    #[serde(default)]
    bookmarks: Vec<BookmarkJson>,
    #[serde(default)]
    excerpts: Vec<ExcerptJson>,
    #[serde(default)]
    free_text: String,
    #[serde(default)]
    sections: BTreeMap<String, String>,
    #[serde(default)]
    form: BTreeMap<String, String>,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
struct AnnJson {
    id: String,
    kind: String,
    color: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    page: Option<u32>,
    #[serde(default)]
    quads: Vec<[f64; 8]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    cfi: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    chapter: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    locator: Option<String>,
    #[serde(default)]
    text: String,
    #[serde(default)]
    before: String,
    #[serde(default)]
    after: String,
    #[serde(default)]
    note: String,
    #[serde(default)]
    created: i64,
    #[serde(default)]
    modified: i64,
}

impl From<Annotation> for AnnJson {
    fn from(a: Annotation) -> Self {
        AnnJson {
            id: a.id,
            kind: a.kind.as_str().to_owned(),
            color: a.color,
            page: a.page,
            quads: a.quads,
            cfi: a.cfi,
            chapter: a.chapter,
            locator: a.locator,
            text: a.text,
            before: a.before,
            after: a.after,
            note: a.note,
            created: a.created_ms,
            modified: a.modified_ms,
        }
    }
}

impl AnnJson {
    fn annotation(&self) -> Annotation {
        Annotation {
            id: self.id.clone(),
            kind: AnnKind::parse(&self.kind),
            color: self.color.clone(),
            page: self.page,
            quads: self.quads.clone(),
            cfi: self.cfi.clone(),
            chapter: self.chapter.clone(),
            locator: self.locator.clone(),
            text: self.text.clone(),
            before: self.before.clone(),
            after: self.after.clone(),
            note: self.note.clone(),
            created_ms: self.created,
            modified_ms: self.modified,
        }
    }
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
struct BookmarkJson {
    id: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    page: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    href: Option<String>,
    #[serde(default)]
    title: String,
    #[serde(default)]
    created: i64,
}

#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
struct ExcerptJson {
    id: String,
    page: u32,
    target: String,
    #[serde(default)]
    created: i64,
}

impl Snapshot {
    fn of(ann: &AnnDoc) -> Self {
        Snapshot {
            annotations: ann.annotations().into_iter().map(Into::into).collect(),
            bookmarks: ann
                .bookmarks()
                .into_iter()
                .map(|b| BookmarkJson {
                    id: b.id,
                    page: b.page,
                    href: b.href,
                    title: b.title,
                    created: b.created_ms,
                })
                .collect(),
            excerpts: ann
                .excerpts()
                .into_iter()
                .map(|e| ExcerptJson {
                    id: e.id,
                    page: e.page,
                    target: e.target,
                    created: e.created_ms,
                })
                .collect(),
            free_text: ann.free_text(),
            sections: ann.sections(),
            form: ann.form_values(),
        }
    }

    fn parse(text: &str) -> Result<Self> {
        serde_json::from_str(text).map_err(|e| Error::Crdt {
            doc: "annotation version".into(),
            message: format!("damaged annotation version: {e}"),
        })
    }

    fn to_json(&self) -> String {
        serde_json::to_string(self).unwrap_or_default()
    }

    /// Changes `ann` from `now` (its content) into this snapshot, touching
    /// only what differs.
    fn apply_to(&self, ann: &AnnDoc, now: &Snapshot) {
        let then: HashMap<&str, &AnnJson> = self
            .annotations
            .iter()
            .map(|a| (a.id.as_str(), a))
            .collect();
        for a in &now.annotations {
            match then.get(a.id.as_str()) {
                None => {
                    ann.delete_annotation(&a.id);
                }
                Some(old) if *old == a => {}
                Some(old) => {
                    let mut moved = (*old).clone();
                    moved.color.clone_from(&a.color);
                    moved.note.clone_from(&a.note);
                    moved.modified = a.modified;
                    if moved == *a {
                        // Only the color or the note changed: keep the
                        // annotation and merge with edits elsewhere.
                        ann.update_annotation(&a.id, Some(&old.color), Some(&old.note), now_ms());
                    } else {
                        ann.delete_annotation(&a.id);
                        ann.insert_annotation(&old.annotation());
                    }
                }
            }
        }
        let current: HashMap<&str, &AnnJson> =
            now.annotations.iter().map(|a| (a.id.as_str(), a)).collect();
        for a in &self.annotations {
            if !current.contains_key(a.id.as_str()) {
                ann.insert_annotation(&a.annotation());
            }
        }
        for b in &now.bookmarks {
            if !self.bookmarks.iter().any(|o| o.id == b.id) {
                ann.remove_bookmark(&b.id);
            }
        }
        for b in &self.bookmarks {
            if !now.bookmarks.contains(b) {
                ann.set_bookmark(&Bookmark {
                    id: b.id.clone(),
                    page: b.page,
                    href: b.href.clone(),
                    title: b.title.clone(),
                    created_ms: b.created,
                });
            }
        }
        for e in &now.excerpts {
            if !self.excerpts.iter().any(|o| o.id == e.id) {
                ann.remove_excerpt(&e.id);
            }
        }
        for e in &self.excerpts {
            if !now.excerpts.contains(e) {
                ann.add_excerpt(&Excerpt {
                    id: e.id.clone(),
                    page: e.page,
                    target: e.target.clone(),
                    created_ms: e.created,
                });
            }
        }
        if self.free_text != now.free_text {
            ann.set_free_text(&self.free_text);
        }
        for key in now.sections.keys() {
            if !self.sections.contains_key(key) {
                ann.set_section(key, "");
            }
        }
        for (key, text) in &self.sections {
            ann.set_section(key, text);
        }
        for name in now.form.keys() {
            if !self.form.contains_key(name) {
                ann.remove_form_value(name);
            }
        }
        for (name, value) in &self.form {
            ann.set_form_value(name, value);
        }
    }
}

/// The version list of a document's annotations.
fn ann_list(item: &ItemId) -> String {
    list_doc_id(&ann_doc_id(item)).unwrap_or_else(|| format!("hist:ann-{item}"))
}

impl Document {
    /// On opening: annotations without versions get their first one.
    pub(super) fn versions_opened(&self) {
        let ann = lock(&self.ann);
        if ann.is_empty() {
            return;
        }
        let snapshot = || Snapshot::of(&ann).to_json();
        // Version history must never keep a document from opening.
        let _ = self.history.opened_with(ann.doc_id(), snapshot);
    }

    /// After a change to the annotations.
    pub(super) fn versions_saved(&self) {
        let ann = lock(&self.ann);
        let _ = self
            .history
            .saved(ann.doc_id(), &Snapshot::of(&ann).to_json());
    }

    /// On close: saves a version of the annotations and of every ink page
    /// changed since their newest versions.
    pub(super) fn checkpoint_versions(&self) -> Result<()> {
        {
            let ann = lock(&self.ann);
            let list = ann_list(&self.item);
            if !ann.is_empty() || self.log.has_doc(&list)? {
                self.history.checkpoint(
                    ann.doc_id(),
                    &Snapshot::of(&ann).to_json(),
                    VersionReason::Edited,
                )?;
            }
        }
        if let Some(book) = self.existing_ink() {
            lock(&book).checkpoint_pages()?;
        }
        Ok(())
    }

    /// Every version of the annotations and of the ink pages, newest
    /// first. Annotation versions have no page; ink versions carry their
    /// PDF page.
    pub fn versions(&self) -> Result<Vec<PageVersion>> {
        let mut out: Vec<PageVersion> = versions_in(&self.log, &ann_list(&self.item))?
            .into_iter()
            .map(|version| PageVersion {
                page_id: None,
                page: None,
                version,
            })
            .collect();
        if self
            .log
            .has_doc(&crate::doc::notebook::book_doc_id(&ink_notebook_id(
                &self.item,
            )))?
            && let Some(book) = self.existing_ink()
        {
            for mut v in lock(&book).page_versions()? {
                v.page = v.page_id.as_ref().and_then(|p| page_of_ink_id(p.as_str()));
                out.push(v);
            }
        }
        sort_newest_first(&mut out);
        Ok(out)
    }

    fn snapshot_at(&self, version: &str) -> Result<Snapshot> {
        Snapshot::parse(&checked_text(&self.log, &ann_list(&self.item), version)?)
    }

    /// The annotations of a snapshot as their Markdown file, without front
    /// matter or anchors.
    fn render(&self, snapshot: &Snapshot) -> String {
        let scratch = AnnDoc::detached(&ann_doc_id(&self.item));
        scratch.init(self.kind.as_str(), lock(&self.ann).created());
        snapshot.apply_to(&scratch, &Snapshot::default());
        crate::docann::markdown::render(&scratch, &self.context(None), true)
    }

    /// The annotations as they were in `version`, as Markdown text.
    pub fn annotations_version_text(&self, version: &str) -> Result<String> {
        Ok(self.render(&self.snapshot_at(version)?))
    }

    /// What changed in the annotations in `version` against the version
    /// before it, word by word, in their Markdown text.
    pub fn annotations_version_changes(&self, version: &str) -> Result<Vec<DiffSpan>> {
        let versions = versions_in(&self.log, &ann_list(&self.item))?;
        let at = versions
            .iter()
            .position(|v| v.id == version)
            .ok_or_else(|| Error::NotFound(format!("version {version}")))?;
        let text = self.annotations_version_text(version)?;
        let before = match versions.get(at + 1) {
            Some(older) => self.annotations_version_text(&older.id)?,
            None => text.clone(),
        };
        Ok(word_diff(&before, &text))
    }

    /// A PNG of an ink page as it was in `version`, on its PDF page when
    /// this build can draw PDFs. `changes` colors added strokes green and
    /// removed ones red.
    pub fn page_version_png(
        &self,
        page: &PageId,
        version: &str,
        scale: f32,
        changes: bool,
    ) -> Result<Vec<u8>> {
        let book = self
            .existing_ink()
            .ok_or_else(|| Error::NotFound(format!("page {page}")))?;
        let pdf_page = page_of_ink_id(page.as_str());
        let background = pdf_page.and_then(|p| {
            let png = self.render_page(p, f64::from(scale)).ok()?;
            let (w, h) = self.page_size(p).ok()?;
            Some((png, w, h))
        });
        let background = background
            .as_ref()
            .map(|(png, w, h)| (png.as_slice(), *w, *h));
        lock(&book).version_png(page, version, scale, changes, background)
    }

    /// Restores the annotations (`page` `None`) or an ink page as they were
    /// in `version`. The change syncs like any edit; the state before is
    /// saved as a version first. An open reader reads the highlights and
    /// ink again afterwards.
    pub fn restore_version(&self, page: Option<&PageId>, version: &str) -> Result<()> {
        if let Some(page) = page {
            let book = self
                .existing_ink()
                .ok_or_else(|| Error::NotFound(format!("page {page}")))?;
            lock(&book).restore_page_version(page, version)?;
            return self.save();
        }
        let list = ann_list(&self.item);
        let then = self.snapshot_at(version)?;
        let from_ms = versions_in(&self.log, &list)?
            .into_iter()
            .find(|v| v.id == version)
            .map(|v| v.time_ms);
        {
            let ann = lock(&self.ann);
            let now = Snapshot::of(&ann);
            if now == then {
                return Ok(());
            }
            self.history
                .checkpoint(ann.doc_id(), &now.to_json(), VersionReason::BeforeChange)?;
            then.apply_to(&ann, &now);
        }
        self.changed()?;
        let restored = Snapshot::of(&lock(&self.ann)).to_json();
        self.history
            .write(&list, &restored, VersionReason::Restored, from_ms, now_ms())?;
        Ok(())
    }

    /// Names a version of the annotations (`page` `None`) or of an ink
    /// page, or clears its name with an empty one.
    pub fn name_version(&self, page: Option<&PageId>, version: &str, name: &str) -> Result<()> {
        match page {
            None => name_in(&self.log, &ann_list(&self.item), version, name),
            Some(page) => {
                let book = self
                    .existing_ink()
                    .ok_or_else(|| Error::NotFound(format!("page {page}")))?;
                lock(&book).name_page_version(page, version, name)
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::*;
    use crate::document::DocRect;
    use crate::edit::tests::{horizontal, pen};
    use crate::library::Library;

    fn library_with(file: &str) -> (tempfile::TempDir, Library) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let fixture = Path::new(env!("CARGO_MANIFEST_DIR"))
            .join("tests/fixtures/documents")
            .join(file);
        lib.import_file(&fixture.to_string_lossy(), "").unwrap();
        (dir, lib)
    }

    fn rect(y: f64) -> DocRect {
        DocRect {
            x: 72.0,
            y,
            width: 200.0,
            height: 14.0,
        }
    }

    #[test]
    fn annotations_keep_versions() {
        let (_dir, lib) = library_with("book.epub");
        let doc = lib.open_document("book.epub").unwrap();
        // Nothing annotated yet: no versions.
        assert!(doc.versions().unwrap().is_empty());
        let a = doc
            .add_highlight(
                AnnKind::Highlight,
                None,
                &[],
                Some("epubcfi(/6/4!/4/2,/1:0,/1:12)".into()),
                "The cell".into(),
                "yellow",
                "First note".into(),
            )
            .unwrap();
        doc.add_bookmark(None, Some("OEBPS/text/ch2.xhtml".into()), "Membrane")
            .unwrap();
        doc.close().unwrap();
        let versions = doc.versions().unwrap();
        assert_eq!(versions.len(), 2);
        assert!(versions.iter().all(|v| v.page_id.is_none()));
        assert_eq!(versions[1].version.reason, VersionReason::First);
        let first = versions[1].version.id.clone();
        let kept = versions[0].version.id.clone();
        assert!(
            doc.annotations_version_text(&kept)
                .unwrap()
                .contains("First note")
        );

        // Change everything, then go back.
        doc.update_highlight(&a.id, "green", "Changed").unwrap();
        doc.add_highlight(
            AnnKind::Underline,
            None,
            &[],
            Some("epubcfi(/6/6!/4/2,/1:0,/1:5)".into()),
            "Lipid".into(),
            "blue",
            String::new(),
        )
        .unwrap();
        doc.close().unwrap();
        let changes = doc
            .annotations_version_changes(&doc.versions().unwrap()[0].version.id)
            .unwrap();
        assert!(
            changes
                .iter()
                .any(|s| s.kind == crate::history::DiffKind::Added && s.text.contains("Changed"))
        );
        doc.restore_version(None, &kept).unwrap();
        let highlights = doc.highlights();
        assert_eq!(highlights.len(), 1);
        assert_eq!(highlights[0].id, a.id);
        assert_eq!(highlights[0].note, "First note");
        let versions = doc.versions().unwrap();
        assert_eq!(versions[0].version.reason, VersionReason::Restored);
        // The state before was saved on close, so no new version for it.
        assert_eq!(versions[1].version.reason, VersionReason::Edited);
        doc.name_version(None, &first, "Empty").unwrap();
        assert!(
            doc.versions()
                .unwrap()
                .iter()
                .any(|v| v.version.name.as_deref() == Some("Empty"))
        );
        // The first version has only the highlight, without the bookmark.
        doc.restore_version(None, &first).unwrap();
        assert!(doc.bookmarks().is_empty());
        assert_eq!(doc.highlights().len(), 1);
    }

    #[test]
    fn ink_on_a_pdf_keeps_versions() {
        let (_dir, lib) = library_with("text.pdf");
        // Without PDFium, opening a PDF can fail once another test tried to
        // load it.
        let Ok(doc) = lib.open_document("text.pdf") else {
            eprintln!("SKIPPED: the PDF could not be opened without PDFium.");
            return;
        };
        doc.set_page_size(0, 595.28, 841.89);
        doc.set_page_size(1, 595.28, 841.89);
        let (book, page) = doc.ink_page(1).unwrap();
        // A page turned to but not written on keeps no version.
        let (_, blank) = doc.ink_page(0).unwrap();
        lock(&lock(&book).open_editor(&blank).unwrap())
            .save()
            .unwrap();
        let editor = lock(&book).open_editor(&page).unwrap();
        {
            let mut ed = lock(&editor);
            ed.add_stroke(pen(), horizontal(300.0)).unwrap();
            ed.save().unwrap();
        }
        doc.close().unwrap();
        lock(&editor).add_stroke(pen(), horizontal(400.0)).unwrap();
        let _ = doc.add_highlight(
            AnnKind::Highlight,
            Some(0),
            &[rect(100.0)],
            None,
            "quote".into(),
            "yellow",
            String::new(),
        );
        doc.close().unwrap();
        let versions = doc.versions().unwrap();
        let ink: Vec<&PageVersion> = versions.iter().filter(|v| v.page_id.is_some()).collect();
        assert_eq!(ink.len(), 2, "{versions:?}");
        assert!(ink.iter().all(|v| v.page == Some(1)));
        let first = ink[1].version.id.clone();
        let png = doc
            .page_version_png(&page, &ink[0].version.id, 0.5, true)
            .unwrap();
        assert!(png.starts_with(b"\x89PNG"));
        doc.restore_version(Some(&page), &first).unwrap();
        assert_eq!(lock(&editor).page().strokes().len(), 1);
        doc.name_version(Some(&page), &first, "Blank").unwrap();
    }

    #[test]
    fn deleting_a_document_for_good_drops_its_versions() {
        let (_dir, lib) = library_with("book.epub");
        let doc = lib.open_document("book.epub").unwrap();
        doc.add_bookmark(None, Some("OEBPS/text/ch2.xhtml".into()), "Membrane")
            .unwrap();
        doc.close().unwrap();
        assert_eq!(doc.versions().unwrap().len(), 1);
        drop(doc);
        let entry = lib.trash_item("book.epub").unwrap();
        lib.delete_trash(&entry.id).unwrap();
        assert!(!crate::history::pruned_docs(lib.log()).unwrap().is_empty());
    }
}
