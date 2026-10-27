// SPDX-License-Identifier: GPL-3.0-or-later

//! Whiteboard pages (PAG-11): a page with no paper edge, from -500,000 to
//! 500,000 pt in both directions, with frames, a minimap and "fit
//! content". The page file has `width` and `height` `null`; in
//! `book.json` the page has the size `whiteboard`.
//!
//! Everything on a page sits in an R-tree (see [`crate::edit`]), so the
//! apps ask only for what is in view ([`crate::edit::PageEditor::strokes_in`])
//! even on a board with hundreds of thousands of strokes.

use std::sync::Arc;

use yrs::Transact;

use crate::book::PageEntry;
use crate::crdt::origin;
use crate::doc::notebook::{Notebook, PageSummary, insert_page};
use crate::doc::page::Page;
use crate::edit::PageEditor;
use crate::error::Result;
use crate::ids::PageId;
use crate::ink::Orientation;

/// Size reported for a whiteboard page: it reaches half of this in every
/// direction from the origin.
pub const EXTENT: f64 = 1_000_000.0;
/// The paper size name of a whiteboard page.
pub const SIZE: &str = "whiteboard";
/// The largest coordinate on a whiteboard, pt.
pub const LIMIT: f64 = 500_000.0;

impl Notebook {
    /// Inserts a whiteboard page at position `at` (clamped).
    pub fn add_whiteboard_page(&self, at: usize) -> Result<PageSummary> {
        let live = self.pages();
        let at = at.min(live.len());
        let order = self.key_at(&live, at)?;
        let id = PageId::generate();
        let page = Page::create(
            Arc::clone(&self.log),
            id.clone(),
            self.page_file(&id),
            None,
            None,
        )?;
        PageEditor::new(page, "blank", false).save()?;
        let entry = PageEntry {
            id: id.clone(),
            order,
            size: SIZE.into(),
            orientation: Orientation::Portrait,
            template: Some("blank".into()),
            bookmark: None,
            deleted_at: None,
            extra: serde_json::Map::new(),
        };
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            insert_page(&self.pages, &mut txn, &entry);
        }
        self.save()?;
        self.page_summary(&id)
    }
}

impl Notebook {
    /// Turns a page into a whiteboard page (used for new whiteboards, whose
    /// first page starts as paper).
    pub(crate) fn make_whiteboard(&self, page: &PageId) -> Result<()> {
        let editor = self.open_editor(page)?;
        {
            let ed = editor.lock().unwrap_or_else(|e| e.into_inner());
            ed.page().set_size(None, None);
            ed.save()?;
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(yrs::Out::YMap(m)) = yrs::Map::get(&self.pages, &txn, page.as_str()) {
                yrs::Map::insert(&m, &mut txn, "size", crate::doc::any_string(SIZE));
                yrs::Map::insert(&m, &mut txn, "template", crate::doc::any_string("blank"));
            }
        }
        self.save()
    }
}

impl crate::Library {
    /// Creates a notebook in `parent` whose one page is a whiteboard.
    pub fn create_whiteboard(&self, parent: &str, title: &str) -> Result<crate::LibraryItem> {
        let item = self.create_notebook_in(parent, title)?;
        let id = item
            .notebook_id
            .as_deref()
            .and_then(|i| crate::NotebookId::parse(i).ok())
            .ok_or_else(|| crate::Error::NotFound(format!("notebook {}", item.path)))?;
        let book = self.open_notebook_shared(&id)?;
        let book = book.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(first) = book.pages().first() {
            book.make_whiteboard(&first.id)?;
        }
        Ok(item)
    }
}

/// Clamps a point to the whiteboard.
pub fn clamp(x: f64, y: f64) -> (f64, f64) {
    (x.clamp(-LIMIT, LIMIT), y.clamp(-LIMIT, LIMIT))
}

#[cfg(test)]
mod tests {
    use crate::Library;
    use crate::ink::{Color, InkPoint, Stroke, StrokeStyle, Tool};

    #[test]
    fn whiteboard_pages_have_no_edges() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Board").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let wb = book.add_whiteboard_page(1).unwrap();
        assert_eq!(wb.kind, "whiteboard");
        assert_eq!(wb.width, super::EXTENT);
        let editor = book.open_editor(&wb.id).unwrap();
        let mut ed = editor.lock().unwrap();
        assert_eq!(ed.page().width(), None);
        let pen = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0);
        ed.add_stroke(
            pen,
            vec![
                InkPoint::new(-400_000.0, -300.0, 0),
                InkPoint::new(-399_990.0, -300.0, 5),
            ],
        )
        .unwrap();
        let b = ed.content_bounds().unwrap();
        assert!(b[0] < -399_999.0);
        assert_eq!(
            ed.strokes_in([-400_100.0, -400.0, -399_900.0, 0.0]).len(),
            1
        );
        assert!(ed.strokes_in([0.0, 0.0, 100.0, 100.0]).is_empty());
        let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
        assert!(json.contains("\"size\": \"whiteboard\""));
        drop(ed);
        let _ = Stroke::bbox;
    }

    #[test]
    fn new_whiteboard_notebooks_start_with_a_board() {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let item = lib.create_whiteboard("", "Ideas").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(item.notebook_id.as_deref().unwrap()).unwrap())
            .unwrap();
        let pages = book.page_summaries();
        assert_eq!(pages.len(), 1);
        assert_eq!(pages[0].kind, "whiteboard");
        assert_eq!(
            book.open_editor(&pages[0].id)
                .unwrap()
                .lock()
                .unwrap()
                .page()
                .width(),
            None
        );
    }

    #[test]
    #[ignore = "release timing test: cargo test --release -- --ignored"]
    fn query_over_200000_strokes() {
        let (_dir, mut ed) = crate::edit::tests::editor();
        let pen = StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0);
        let layer = crate::ids::LayerId::main();
        let mut z = None::<String>;
        let mut strokes = Vec::with_capacity(200_000);
        for i in 0..200_000u32 {
            let key = crate::order::key_after(z.as_deref()).unwrap();
            z = Some(key.clone());
            let x = f64::from(i % 500) * 40.0 - 10_000.0;
            let y = f64::from(i / 500) * 40.0 - 8_000.0;
            let pts = (0..8)
                .map(|k| InkPoint::new(x + f64::from(k) * 3.0, y, k))
                .collect();
            strokes.push(ed.new_stroke(&layer, key, pen.clone(), pts));
        }
        let t = std::time::Instant::now();
        ed.commit(Vec::new(), strokes);
        eprintln!(
            "committed 200,000 strokes in {} ms",
            t.elapsed().as_millis()
        );
        let t = std::time::Instant::now();
        let mut found = 0;
        for k in 0..100 {
            let x = f64::from(k) * 50.0;
            found += ed.strokes_in([x, 0.0, x + 800.0, 600.0]).len();
        }
        let ms = t.elapsed().as_secs_f64() * 1000.0 / 100.0;
        eprintln!("viewport query over 200,000 strokes: {ms:.2} ms each ({found} found)");
        assert!(ms < 16.0, "{ms} ms");
    }
}
