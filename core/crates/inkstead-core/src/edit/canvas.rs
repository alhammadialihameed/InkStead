// SPDX-License-Identifier: GPL-3.0-or-later

//! Edits that span pages of a notebook: moving a selection to another
//! page as one undo step (PEN-13), inserting space with overflow to the
//! next page (PEN-25), and undo and redo that follow such linked steps.
//!
//! A move between pages is two undo steps, one on each page, that carry
//! the same token. Undoing either one undoes the other too; the other
//! page's app gets that change with its next
//! [`PageEditor::take_remote_change`].

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};

use serde_json::json;

use crate::doc::notebook::Notebook;
use crate::error::{Error, Result};
use crate::ids::{LayerId, PageId};
use crate::ink::Stroke;
use crate::ink::geometry::{self, Transform};
use crate::objects::{self as obj, ObjectJson};

use super::{PageChange, PageEditor, Selection, StepLink};

static NEXT_TOKEN: AtomicU64 = AtomicU64::new(1);

fn token() -> u64 {
    // Unique within the process; links only live in memory.
    NEXT_TOKEN.fetch_add(1, Ordering::Relaxed)
}

fn lock(e: &Arc<Mutex<PageEditor>>) -> std::sync::MutexGuard<'_, PageEditor> {
    e.lock().unwrap_or_else(|e| e.into_inner())
}

/// Top margin where content pushed to the next page lands, pt.
const OVERFLOW_TOP: f64 = 36.0;

impl PageEditor {
    /// Takes the selected items off this page as one linked step and
    /// returns them as they were.
    fn take_items(
        &mut self,
        sel: &Selection,
        link: StepLink,
    ) -> (PageChange, Vec<Stroke>, Vec<ObjectJson>) {
        let objects = self.selected_objects(sel);
        // A table's or sticky note's ink goes to the other page with it.
        let strokes = self.with_anchored(self.selected_strokes(sel), &objects);
        let change = self.commit_linked(
            strokes.clone(),
            Vec::new(),
            objects.clone(),
            Vec::new(),
            Some(link),
        );
        (change, strokes, objects)
    }

    /// Puts items onto this page, on top of their layers in their own
    /// order, as one linked step.
    fn put_items(
        &mut self,
        mut strokes: Vec<Stroke>,
        mut objects: Vec<ObjectJson>,
        link: StepLink,
    ) -> PageChange {
        let mut items: Vec<(String, bool, usize)> = strokes
            .iter()
            .enumerate()
            .map(|(i, s)| (s.z.clone(), true, i))
            .chain(
                objects
                    .iter()
                    .enumerate()
                    .map(|(i, o)| (obj::z_of(o).to_owned(), false, i)),
            )
            .collect();
        items.sort();
        let mut last: HashMap<String, String> = HashMap::new();
        for (_, is_stroke, i) in items {
            let layer = if is_stroke {
                strokes[i].layer.to_string()
            } else {
                obj::layer_of(&objects[i])
            };
            let z = match last.get(&layer) {
                Some(prev) => crate::order::key_after(Some(prev)).ok(),
                None => LayerId::parse(&layer)
                    .ok()
                    .and_then(|l| self.top_z(&l).ok()),
            };
            let Some(z) = z else { continue };
            if is_stroke {
                strokes[i].z = z.clone();
            } else {
                objects[i].insert("z".into(), json!(z.clone()));
            }
            last.insert(layer, z);
        }
        let locked = self.is_locked();
        self.set_locked(false);
        let change = self.commit_linked(Vec::new(), strokes, Vec::new(), objects, Some(link));
        self.set_locked(locked);
        change
    }

    /// Moves items at or below `y` by `dy` (negative only into empty
    /// space). Returns the change and how far content now runs past
    /// `bottom`.
    fn shift_below(&mut self, y: f64, dy: f64, bottom: Option<f64>) -> Result<(PageChange, f64)> {
        self.check_unlocked()?;
        let below: Vec<Stroke> = self
            .entries
            .values()
            .filter(|e| e.view.bbox[1] >= y && self.editable_layer(&e.stroke.layer))
            .map(|e| e.stroke.clone())
            .collect();
        let below_objects: Vec<ObjectJson> = self
            .objects
            .values()
            .filter(|o| {
                super::view_bbox(&o.view)[1] >= y
                    && !obj::is_locked(&o.json)
                    && self.editable_layer_str(&o.view.layer)
            })
            .map(|o| o.json.clone())
            .collect();
        let mut dy = dy;
        if dy < 0.0 {
            // Only empty space can be removed.
            let above = self
                .entries
                .values()
                .map(|e| e.view.bbox)
                .chain(self.objects.values().map(|o| super::view_bbox(&o.view)))
                .filter(|b| b[1] < y)
                .map(|b| b[3])
                .fold(f64::MIN, f64::max);
            let room = if above == f64::MIN {
                y.max(0.0)
            } else {
                (y - above).max(0.0)
            };
            dy = dy.max(-room);
        }
        let m: Transform = [1.0, 0.0, 0.0, 1.0, 0.0, dy];
        let after: Vec<Stroke> = below
            .iter()
            .map(|s| {
                let mut s = s.clone();
                let old = s.transform.unwrap_or(geometry::IDENTITY);
                s.transform = Some(geometry::compose(&m, &old));
                s
            })
            .collect();
        let obj_after: Vec<ObjectJson> = below_objects
            .iter()
            .map(|o| {
                let mut o = o.clone();
                obj::transform(&mut o, &m);
                o
            })
            .collect();
        let change = self.commit_all(below, after, below_objects, obj_after);
        let overflow = match bottom {
            Some(b) => {
                let low = self
                    .entries
                    .values()
                    .map(|e| e.view.bbox[3])
                    .chain(self.objects.values().map(|o| super::view_bbox(&o.view)[3]))
                    .fold(f64::MIN, f64::max);
                (low - b).max(0.0)
            }
            None => 0.0,
        };
        Ok((change, overflow))
    }

    /// Everything whose box runs past `bottom`.
    fn past(&self, bottom: f64) -> Selection {
        Selection {
            strokes: self
                .entries
                .values()
                .filter(|e| e.view.bbox[3] > bottom && self.editable_layer(&e.stroke.layer))
                .map(|e| e.stroke.id.clone())
                .collect(),
            objects: self
                .objects
                .values()
                .filter(|o| super::view_bbox(&o.view)[3] > bottom && !obj::is_locked(&o.json))
                .map(|o| o.view.id.clone())
                .collect(),
            locked_skipped: 0,
        }
    }
}

impl Notebook {
    /// Moves a selection from one page to another (lasso "Move to page"),
    /// applying `m` on the way. One undo step on each page, linked.
    /// Returns the change on the source page; the target page gets its
    /// change with its next remote change.
    pub fn move_items(
        &self,
        from: &PageId,
        sel: &Selection,
        to: &PageId,
        m: &Transform,
    ) -> Result<PageChange> {
        if from == to {
            let editor = self.open_editor(from)?;
            return Ok(lock(&editor).transform_items(sel, m));
        }
        let src = self.open_editor(from)?;
        let dst = self.open_editor(to)?;
        lock(&src).check_unlocked()?;
        lock(&dst).check_unlocked()?;
        let t = token();
        let (change, strokes, objects) = lock(&src).take_items(
            sel,
            StepLink {
                page: to.clone(),
                token: t,
            },
        );
        let strokes: Vec<Stroke> = strokes
            .into_iter()
            .map(|mut s| {
                let old = s.transform.unwrap_or(geometry::IDENTITY);
                s.transform = Some(geometry::compose(m, &old));
                s
            })
            .collect();
        let objects: Vec<ObjectJson> = objects
            .into_iter()
            .map(|mut o| {
                obj::transform(&mut o, m);
                o
            })
            .collect();
        {
            let mut d = lock(&dst);
            let added = d.put_items(
                strokes,
                objects,
                StepLink {
                    page: from.clone(),
                    token: t,
                },
            );
            d.external.merge(added);
            d.save()?;
        }
        lock(&src).save()?;
        Ok(change)
    }

    /// Undo on a page, following a link to another page.
    pub fn undo_page(&self, page: &PageId) -> Result<PageChange> {
        let editor = self.open_editor(page)?;
        let (change, link) = lock(&editor).undo_step();
        if let Some(l) = link {
            let other = self.open_editor(&l.page)?;
            lock(&other).replay_linked(l.token, true);
        }
        Ok(change)
    }

    /// Redo on a page, following a link to another page.
    pub fn redo_page(&self, page: &PageId) -> Result<PageChange> {
        let editor = self.open_editor(page)?;
        let (change, link) = lock(&editor).redo_step();
        if let Some(l) = link {
            let other = self.open_editor(&l.page)?;
            lock(&other).replay_linked(l.token, false);
        }
        Ok(change)
    }

    /// Inserts (or with a negative `dy` removes empty) space at `y` on a
    /// page (PEN-25). Content pushed past the bottom moves to a new page
    /// after this one when `push_to_next`, otherwise the page grows.
    /// Returns the ids of the pages that changed.
    pub fn insert_space(
        &self,
        page: &PageId,
        y: f64,
        dy: f64,
        push_to_next: bool,
    ) -> Result<Vec<String>> {
        if !dy.is_finite() || !y.is_finite() {
            return Err(Error::InvalidArgument(
                "insert space needs finite numbers".into(),
            ));
        }
        let summary = self.page_summary(page)?;
        let editor = self.open_editor(page)?;
        let height = lock(&editor).page().height();
        let (_, overflow) = lock(&editor).shift_below(y, dy, height)?;
        let mut changed = vec![page.to_string()];
        if overflow > 0.0
            && let Some(h) = height
        {
            if push_to_next {
                let next = self.insert_page(summary.index as usize + 1, &summary.template)?;
                let sel = lock(&editor).past(h);
                let top = lock(&editor).selection_bounds(&sel).map_or(h, |b| b[1]);
                let m: Transform = [1.0, 0.0, 0.0, 1.0, 0.0, OVERFLOW_TOP - top];
                self.move_items(page, &sel, &next.id, &m)?;
                changed.push(next.id.to_string());
            } else {
                let new_h = h + overflow + OVERFLOW_TOP;
                lock(&editor)
                    .page()
                    .set_size(Some(summary.width), Some(new_h));
                self.set_page_extra(page, "width", Some(json!(summary.width)))?;
                self.set_page_extra(page, "height", Some(json!(new_h)))?;
                self.save()?;
            }
        }
        lock(&editor).save()?;
        Ok(changed)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Library;
    use crate::ink::{Color, InkPoint, StrokeStyle, Tool};

    fn book() -> (tempfile::TempDir, Library, Notebook) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Moves").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        (dir, lib, book)
    }

    fn pen() -> StrokeStyle {
        StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0)
    }

    fn line(y: f64) -> Vec<crate::ink::InkPoint> {
        (0..20)
            .map(|i| InkPoint::new(50.0 + f64::from(i) * 5.0, y, i as u32))
            .collect()
    }

    #[test]
    fn move_to_another_page_is_one_undo_step() {
        let (_dir, _lib, book) = book();
        let p1 = book.pages()[0].id.clone();
        let p2 = book.insert_page(1, "lined").unwrap().id;
        let e1 = book.open_editor(&p1).unwrap();
        let e2 = book.open_editor(&p2).unwrap();
        let s = lock(&e1).add_stroke(pen(), line(100.0)).unwrap();
        let sel = Selection {
            strokes: vec![s.id.clone()],
            ..Selection::default()
        };
        let change = book
            .move_items(&p1, &sel, &p2, &[1.0, 0.0, 0.0, 1.0, 0.0, 50.0])
            .unwrap();
        assert_eq!(change.removed, vec![s.id.clone()]);
        assert!(lock(&e1).strokes().is_empty());
        let remote = lock(&e2).take_remote_change().unwrap();
        assert_eq!(remote.added.len(), 1);
        assert!(remote.added[0].bbox[1] > 140.0);
        // Undo on the target page brings it back on the source page too.
        book.undo_page(&p2).unwrap();
        assert!(lock(&e2).strokes().is_empty());
        assert_eq!(lock(&e1).strokes().len(), 1);
        assert!(lock(&e1).has_remote_change());
        book.redo_page(&p1).unwrap();
        assert_eq!(lock(&e2).strokes().len(), 1);
        assert!(lock(&e1).strokes().is_empty());
    }

    #[test]
    fn a_sticky_note_moved_to_another_page_takes_its_ink() {
        let (_dir, _lib, book) = book();
        let p1 = book.pages()[0].id.clone();
        let p2 = book.insert_page(1, "lined").unwrap().id;
        let e1 = book.open_editor(&p1).unwrap();
        let e2 = book.open_editor(&p2).unwrap();
        let note = lock(&e1)
            .add_object(r#"{"type":"sticky","x":100,"y":100}"#)
            .unwrap();
        let ink = {
            let mut ed = lock(&e1);
            let main = crate::ids::LayerId::main();
            let pts: Vec<InkPoint> = (0..10)
                .map(|i| InkPoint::new(120.0 + f64::from(i) * 3.0, 150.0, i as u32))
                .collect();
            let mut s = ed.new_stroke(&main, ed.top_z(&main).unwrap(), pen(), pts);
            ed.anchor_new_stroke(&mut s);
            let id = s.id.clone();
            ed.commit(Vec::new(), vec![s]);
            id
        };
        assert_eq!(lock(&e1).anchored_strokes(&note.id), vec![ink.clone()]);
        let sel = Selection {
            objects: vec![note.id.clone()],
            ..Selection::default()
        };
        book.move_items(&p1, &sel, &p2, &geometry::IDENTITY)
            .unwrap();
        assert!(lock(&e1).stroke(&ink).is_none(), "no ink is left behind");
        assert_eq!(lock(&e2).anchored_strokes(&note.id), vec![ink.clone()]);
        // One undo step brings both back.
        book.undo_page(&p2).unwrap();
        assert_eq!(lock(&e1).anchored_strokes(&note.id), vec![ink]);
    }

    #[test]
    fn insert_space_pushes_to_a_new_page() {
        let (_dir, _lib, book) = book();
        let p1 = book.pages()[0].id.clone();
        let e1 = book.open_editor(&p1).unwrap();
        let top = lock(&e1).add_stroke(pen(), line(100.0)).unwrap();
        let low = lock(&e1).add_stroke(pen(), line(780.0)).unwrap();
        // Removing space above content stops at the content.
        book.insert_space(&p1, 300.0, -500.0, true).unwrap();
        let moved_up = lock(&e1).stroke(&low.id).unwrap().transform.unwrap()[5];
        assert!((-200.0..0.0).contains(&moved_up), "{moved_up}");
        lock(&e1).undo();
        let changed = book.insert_space(&p1, 200.0, 120.0, true).unwrap();
        assert_eq!(changed.len(), 2);
        assert!(lock(&e1).stroke(&low.id).is_none());
        assert!(lock(&e1).stroke(&top.id).is_some());
        let next = PageId::parse(&changed[1]).unwrap();
        let e2 = book.open_editor(&next).unwrap();
        let moved = lock(&e2).strokes();
        assert_eq!(moved.len(), 1);
        assert!(moved[0].bbox[1] < 60.0);
        // Extending instead of pushing: the page grows.
        let p3 = book.insert_page(5, "lined").unwrap().id;
        let e3 = book.open_editor(&p3).unwrap();
        lock(&e3).add_stroke(pen(), line(800.0)).unwrap();
        book.insert_space(&p3, 700.0, 200.0, false).unwrap();
        assert!(book.page_summary(&p3).unwrap().height > 1000.0);
    }
}
