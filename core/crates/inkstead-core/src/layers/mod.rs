// SPDX-License-Identifier: GPL-3.0-or-later

//! Layers (PEN-20): notebook-wide layers with a name, order, visibility,
//! lock and opacity, hidden on single pages, deleted for 30 days before
//! they are gone, duplicated and merged down.
//!
//! Strokes and objects keep their layer id. A deleted layer keeps its
//! content in the pages, hidden and untouchable, so restoring it brings
//! everything back. After 30 days it is no longer listed or restorable.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use serde_json::json;
use yrs::{Any, Map, MapPrelim, Out, Transact};

use crate::book::Layer;
use crate::crdt::origin;
use crate::doc::any_string;
use crate::doc::notebook::{Notebook, insert_layer};
use crate::doc::page::Page;
use crate::edit::{LayerState, PageEditor};
use crate::error::{Error, Result};
use crate::ids::{LayerId, PageId};
use crate::util::now_ms;

/// How long a deleted layer can be restored.
pub const RESTORE_DAYS: i64 = 30;
/// The most live layers a notebook can have (Q-PEN-6).
pub const MAX_LAYERS: usize = 64;
const DAY_MS: i64 = 24 * 60 * 60 * 1000;

/// A layer as the layers panel shows it for one page.
#[derive(Clone, Debug, PartialEq)]
pub struct LayerInfo {
    pub id: String,
    pub name: String,
    pub order: String,
    pub visible: bool,
    pub locked: bool,
    pub opacity: f64,
    /// Hidden on the page the list was made for.
    pub hidden_on_page: bool,
    /// When the layer was deleted, Unix ms; `None` for a live layer.
    pub deleted_at: Option<i64>,
}

fn deleted_at(l: &Layer) -> Option<i64> {
    l.extra.get("deletedAt").and_then(serde_json::Value::as_i64)
}

fn hidden_on(l: &Layer) -> Vec<String> {
    l.extra
        .get("hiddenOn")
        .and_then(serde_json::Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|v| v.as_str().map(str::to_owned))
                .collect()
        })
        .unwrap_or_default()
}

/// True while a layer deleted at `at` can still be restored.
pub fn restorable(at: i64, now: i64) -> bool {
    now - at < RESTORE_DAYS * DAY_MS
}

impl Notebook {
    /// The layers for one page, bottom to top. Deleted layers that can
    /// still be restored are listed with `deleted_at`.
    pub fn layer_infos(&self, page: &PageId) -> Vec<LayerInfo> {
        let now = now_ms();
        self.layers()
            .into_iter()
            .filter(|l| deleted_at(l).is_none_or(|d| restorable(d, now)))
            .map(|l| LayerInfo {
                hidden_on_page: hidden_on(&l).iter().any(|p| p == page.as_str()),
                deleted_at: deleted_at(&l),
                id: l.id.to_string(),
                name: l.name,
                order: l.order,
                visible: l.visible,
                locked: l.locked,
                opacity: l.opacity,
            })
            .collect()
    }

    /// How each layer looks on a page, for its editor.
    pub fn layer_states(&self, page: &PageId) -> HashMap<LayerId, LayerState> {
        self.layers()
            .into_iter()
            .map(|l| {
                let state = LayerState {
                    order: l.order.clone(),
                    visible: l.visible && !hidden_on(&l).iter().any(|p| p == page.as_str()),
                    locked: l.locked,
                    deleted: deleted_at(&l).is_some(),
                    opacity: l.opacity,
                };
                (l.id, state)
            })
            .collect()
    }

    /// Pushes layer states and page locks to every open editor.
    pub(crate) fn refresh_editors(&self) {
        let open: Vec<(PageId, Arc<Mutex<PageEditor>>)> = self
            .editors
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .iter()
            .filter_map(|(id, w)| w.upgrade().map(|e| (id.clone(), e)))
            .collect();
        for (id, editor) in open {
            let states = self.layer_states(&id);
            let locked = self.page_locked(&id);
            let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
            ed.set_layers(states);
            ed.set_locked(locked);
            let active = ed.active_layer().clone();
            if !self.is_live_layer(&active)
                && let Some(top) = self.live_layers().last()
            {
                ed.set_active_layer(top.id.clone());
            }
        }
    }

    fn live_layers(&self) -> Vec<Layer> {
        self.layers()
            .into_iter()
            .filter(|l| deleted_at(l).is_none())
            .collect()
    }

    fn is_live_layer(&self, id: &LayerId) -> bool {
        self.live_layers().iter().any(|l| &l.id == id)
    }

    fn layer(&self, id: &str) -> Result<Layer> {
        self.layers()
            .into_iter()
            .find(|l| l.id.as_str() == id)
            .ok_or_else(|| Error::NotFound(format!("layer {id}")))
    }

    fn info_of(&self, id: &LayerId) -> Result<LayerInfo> {
        let page = self
            .pages()
            .first()
            .map(|p| p.id.clone())
            .unwrap_or_else(PageId::generate);
        self.layer_infos(&page)
            .into_iter()
            .find(|l| l.id == id.as_str())
            .ok_or_else(|| Error::NotFound(format!("layer {id}")))
    }

    fn write_layer(&self, layer: &Layer) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            insert_layer(&self.layers, &mut txn, layer);
        }
        self.save()?;
        self.refresh_editors();
        Ok(())
    }

    fn set_layer_field(&self, id: &str, key: &str, value: Any) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            let Some(Out::YMap(m)) = self.layers.get(&txn, id) else {
                return Err(Error::NotFound(format!("layer {id}")));
            };
            m.insert(&mut txn, key, value);
        }
        self.save()?;
        self.refresh_editors();
        Ok(())
    }

    /// Adds a layer right above `above` (on top when `None`).
    pub fn add_layer(&self, name: &str, above: Option<&str>) -> Result<LayerInfo> {
        let live = self.live_layers();
        if live.len() >= MAX_LAYERS {
            return Err(Error::InvalidArgument(format!(
                "a notebook has at most {MAX_LAYERS} layers"
            )));
        }
        let (lo, hi) = match above {
            Some(a) => {
                let i = live
                    .iter()
                    .position(|l| l.id.as_str() == a)
                    .ok_or_else(|| Error::NotFound(format!("layer {a}")))?;
                (
                    Some(live[i].order.clone()),
                    live.get(i + 1).map(|l| l.order.clone()),
                )
            }
            None => (live.last().map(|l| l.order.clone()), None),
        };
        let order = crate::order::key_between(lo.as_deref(), hi.as_deref())
            .map_err(|e| Error::InvalidArgument(e.to_string()))?;
        let name = if name.trim().is_empty() {
            format!("Layer {}", live.len() + 1)
        } else {
            name.to_owned()
        };
        let layer = Layer {
            id: LayerId::generate(),
            name,
            order,
            visible: true,
            locked: false,
            opacity: 1.0,
            extra: serde_json::Map::new(),
        };
        self.write_layer(&layer)?;
        self.info_of(&layer.id)
    }

    /// Renames a layer or changes its visibility, lock or opacity. Fields
    /// that did not change are not written, so edits from two devices
    /// merge.
    pub fn update_layer(&self, info: &LayerInfo) -> Result<()> {
        let now = self.layer(&info.id)?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            let Some(Out::YMap(m)) = self.layers.get(&txn, info.id.as_str()) else {
                return Err(Error::NotFound(format!("layer {}", info.id)));
            };
            if now.name != info.name {
                m.insert(&mut txn, "name", any_string(&info.name));
            }
            if now.visible != info.visible {
                m.insert(&mut txn, "visible", Any::Bool(info.visible));
            }
            if now.locked != info.locked {
                m.insert(&mut txn, "locked", Any::Bool(info.locked));
            }
            let opacity = info.opacity.clamp(0.0, 1.0);
            if (now.opacity - opacity).abs() > 1e-9 {
                m.insert(&mut txn, "opacity", Any::from(opacity));
            }
        }
        self.save()?;
        self.refresh_editors();
        Ok(())
    }

    /// Hides or shows a layer on one page only.
    pub fn set_layer_hidden_on(&self, id: &str, page: &PageId, hidden: bool) -> Result<()> {
        self.layer(id)?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            let Some(Out::YMap(m)) = self.layers.get(&txn, id) else {
                return Err(Error::NotFound(format!("layer {id}")));
            };
            let pages = match m.get(&txn, "hiddenOn") {
                Some(Out::YMap(h)) => h,
                _ => m.insert(&mut txn, "hiddenOn", MapPrelim::default()),
            };
            if hidden {
                pages.insert(&mut txn, page.as_str(), Any::Bool(true));
            } else {
                pages.remove(&mut txn, page.as_str());
            }
        }
        self.save()?;
        self.refresh_editors();
        Ok(())
    }

    /// Moves a layer to position `to` among the live layers, bottom up.
    pub fn move_layer(&self, id: &str, to: usize) -> Result<()> {
        let mut live = self.live_layers();
        let from = live
            .iter()
            .position(|l| l.id.as_str() == id)
            .ok_or_else(|| Error::NotFound(format!("layer {id}")))?;
        live.remove(from);
        let to = to.min(live.len());
        let lo = to.checked_sub(1).map(|i| live[i].order.clone());
        let hi = live.get(to).map(|l| l.order.clone());
        let order = crate::order::key_between(lo.as_deref(), hi.as_deref())
            .map_err(|e| Error::InvalidArgument(e.to_string()))?;
        self.set_layer_field(id, "order", any_string(&order))
    }

    /// Deletes a layer (PEN-20): it can be restored for 30 days. The last
    /// live layer cannot be deleted.
    pub fn delete_layer(&self, id: &str) -> Result<()> {
        let layer = self.layer(id)?;
        if deleted_at(&layer).is_some() {
            return Ok(());
        }
        if self.live_layers().len() <= 1 {
            return Err(Error::InvalidArgument(
                "a notebook keeps at least one layer".into(),
            ));
        }
        self.set_layer_field(id, "deletedAt", Any::from(now_ms()))
    }

    /// Restores a deleted layer, if it was deleted less than 30 days ago.
    pub fn restore_layer(&self, id: &str) -> Result<()> {
        self.restore_layer_at(id, now_ms())
    }

    pub(crate) fn restore_layer_at(&self, id: &str, now: i64) -> Result<()> {
        let layer = self.layer(id)?;
        let Some(at) = deleted_at(&layer) else {
            return Ok(());
        };
        if !restorable(at, now) {
            return Err(Error::NotFound(format!(
                "layer {id} was deleted more than {RESTORE_DAYS} days ago"
            )));
        }
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if let Some(Out::YMap(m)) = self.layers.get(&txn, id) {
                m.remove(&mut txn, "deletedAt");
            }
        }
        self.save()?;
        self.refresh_editors();
        Ok(())
    }

    /// Runs `f` on the editor of every live page: the open one when the
    /// page is open, otherwise a fresh one that is saved afterwards.
    pub(crate) fn for_each_page(
        &self,
        mut f: impl FnMut(&PageId, &mut PageEditor) -> Result<()>,
    ) -> Result<()> {
        for entry in self.pages() {
            match self.cached_editor(&entry.id) {
                Some(editor) => {
                    let mut ed = editor.lock().unwrap_or_else(|e| e.into_inner());
                    f(&entry.id, &mut ed)?;
                    ed.save()?;
                }
                None => {
                    let page = Page::open(
                        Arc::clone(&self.log),
                        entry.id.clone(),
                        self.page_file(&entry.id),
                    )?;
                    let mut ed =
                        PageEditor::new(page, entry.template.as_deref().unwrap_or(""), false);
                    ed.set_paper_color(crate::paper::color_of(&entry));
                    ed.set_rotation(crate::turn::rotation_of(&entry));
                    ed.set_layers(self.layer_states(&entry.id));
                    f(&entry.id, &mut ed)?;
                    ed.save()?;
                }
            }
        }
        Ok(())
    }

    /// Copies a layer with everything on it, on every page, right above
    /// it.
    pub fn duplicate_layer(&self, id: &str) -> Result<LayerInfo> {
        let src = self.layer(id)?;
        let copy = self.add_layer(&format!("{} copy", src.name), Some(id))?;
        let target = LayerId::parse(&copy.id).map_err(|e| Error::InvalidArgument(e.to_string()))?;
        if src.locked || !src.visible {
            // Copy as it is: the copy takes the source's state.
            let mut info = copy.clone();
            info.locked = src.locked;
            info.visible = src.visible;
            info.opacity = src.opacity;
            self.update_layer(&info)?;
        }
        self.for_each_page(|_, ed| {
            ed.copy_layer_to(&src.id, &target);
            Ok(())
        })?;
        self.info_of(&target)
    }

    /// Moves everything on a layer into the layer below it, on every page,
    /// above that layer's own content; then removes the layer.
    pub fn merge_layer_down(&self, id: &str) -> Result<()> {
        let live = self.live_layers();
        let i = live
            .iter()
            .position(|l| l.id.as_str() == id)
            .ok_or_else(|| Error::NotFound(format!("layer {id}")))?;
        if i == 0 {
            return Err(Error::InvalidArgument(
                "the bottom layer has nothing below it".into(),
            ));
        }
        let (src, dst) = (live[i].id.clone(), live[i - 1].id.clone());
        self.for_each_page(|_, ed| {
            ed.move_layer_content(&src, &dst);
            Ok(())
        })?;
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            self.layers.remove(&mut txn, id);
        }
        self.save()?;
        self.refresh_editors();
        Ok(())
    }

    /// Whether a page is locked against editing (PAG-20).
    pub fn page_locked(&self, page: &PageId) -> bool {
        self.all_pages()
            .into_iter()
            .find(|p| &p.id == page)
            .and_then(|p| p.extra.get("locked").and_then(serde_json::Value::as_bool))
            .unwrap_or(false)
    }

    /// Locks or unlocks a page (PAG-20).
    pub fn set_page_locked(&self, page: &PageId, locked: bool) -> Result<()> {
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            let Some(Out::YMap(m)) = self.pages.get(&txn, page.as_str()) else {
                return Err(Error::NotFound(format!("page {page}")));
            };
            if locked {
                m.insert(&mut txn, "locked", Any::Bool(true));
            } else {
                m.remove(&mut txn, "locked");
            }
        }
        self.save()?;
        self.refresh_editors();
        Ok(())
    }

    /// The notebook opens in read mode (PAG-20, `view.openIn`).
    pub fn open_in_read(&self) -> bool {
        self.view_setting("openIn")
            .as_ref()
            .and_then(serde_json::Value::as_str)
            == Some("read")
    }

    pub fn set_open_in_read(&self, read: bool) -> Result<()> {
        self.set_view_setting("openIn", read.then(|| json!("read")))
    }

    /// One of the notebook's view settings (`meta.view`, PAG-09, PAG-20).
    pub(crate) fn view_setting(&self, key: &str) -> Option<serde_json::Value> {
        self.to_book()
            .extra
            .get("view")
            .and_then(|v| v.get(key))
            .cloned()
    }

    /// Sets (or with `None` removes) one view setting, keeping the others.
    pub(crate) fn set_view_setting(
        &self,
        key: &str,
        value: Option<serde_json::Value>,
    ) -> Result<()> {
        let book = self.to_book();
        let mut view = book
            .extra
            .get("view")
            .and_then(serde_json::Value::as_object)
            .cloned()
            .unwrap_or_default();
        match value {
            Some(value) => view.insert(key.into(), value),
            None => view.remove(key),
        };
        {
            let mut txn = self.state.doc.transact_mut_with(origin::LOCAL_UI);
            if view.is_empty() {
                self.meta.remove(&mut txn, "view");
            } else {
                self.meta.insert(
                    &mut txn,
                    "view",
                    crate::util::json_to_any(&serde_json::Value::Object(view)),
                );
            }
        }
        self.save()
    }
}

impl PageEditor {
    /// Copies every stroke and object on `from` to `to`, with new ids.
    /// Not an undo step of its own on other pages; on this page it is one.
    pub(crate) fn copy_layer_to(&mut self, from: &LayerId, to: &LayerId) {
        let strokes: Vec<crate::ink::Stroke> = self
            .entries
            .values()
            .filter(|e| &e.stroke.layer == from)
            .map(|e| e.stroke.clone())
            .collect();
        let objects: Vec<crate::objects::ObjectJson> = self
            .objects
            .values()
            .filter(|o| o.view.layer == from.as_str())
            .map(|o| o.json.clone())
            .collect();
        if strokes.is_empty() && objects.is_empty() {
            return;
        }
        let (mut strokes, mut objects) = crate::edit::fragment::renumber(strokes, objects);
        for s in &mut strokes {
            s.layer = to.clone();
        }
        for o in &mut objects {
            o.insert("layer".into(), json!(to.as_str()));
        }
        let locked = self.is_locked();
        self.set_locked(false);
        self.commit_all(Vec::new(), strokes, Vec::new(), objects);
        self.set_locked(locked);
    }

    /// Moves everything on `from` onto `to`, above what `to` holds,
    /// keeping its order.
    pub(crate) fn move_layer_content(&mut self, from: &LayerId, to: &LayerId) {
        let mut strokes: Vec<crate::ink::Stroke> = self
            .entries
            .values()
            .filter(|e| &e.stroke.layer == from)
            .map(|e| e.stroke.clone())
            .collect();
        let mut objects: Vec<crate::objects::ObjectJson> = self
            .objects
            .values()
            .filter(|o| o.view.layer == from.as_str())
            .map(|o| o.json.clone())
            .collect();
        if strokes.is_empty() && objects.is_empty() {
            return;
        }
        strokes.sort_by(|a, b| a.z.cmp(&b.z).then(a.id.cmp(&b.id)));
        objects.sort_by(|a, b| crate::objects::z_of(a).cmp(crate::objects::z_of(b)));
        // One order: strokes and objects by their z.
        let mut keys: Vec<(String, bool, usize)> = strokes
            .iter()
            .enumerate()
            .map(|(i, s)| (s.z.clone(), true, i))
            .chain(
                objects
                    .iter()
                    .enumerate()
                    .map(|(i, o)| (crate::objects::z_of(o).to_owned(), false, i)),
            )
            .collect();
        keys.sort();
        let Ok(mut z) = self.top_z(to) else { return };
        let mut new_strokes = strokes.clone();
        let mut new_objects = objects.clone();
        for (_, is_stroke, i) in keys {
            if is_stroke {
                new_strokes[i].layer = to.clone();
                new_strokes[i].z = z.clone();
            } else {
                new_objects[i].insert("layer".into(), json!(to.as_str()));
                new_objects[i].insert("z".into(), json!(z.clone()));
            }
            let Ok(next) = crate::order::key_after(Some(&z)) else {
                return;
            };
            z = next;
        }
        let locked = self.is_locked();
        self.set_locked(false);
        self.commit_all(strokes, new_strokes, objects, new_objects);
        self.set_locked(locked);
    }
}

#[cfg(test)]
mod merge_tests;

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Library;
    use crate::ink::{Color, InkPoint, StrokeStyle, Tool};

    fn book() -> (tempfile::TempDir, Library, crate::Notebook) {
        let dir = tempfile::tempdir().unwrap();
        let lib = Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Layers").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        (dir, lib, book)
    }

    fn line(y: f64) -> Vec<InkPoint> {
        (0..20)
            .map(|i| InkPoint::new(f64::from(i) * 5.0, y, i as u32))
            .collect()
    }

    fn pen() -> StrokeStyle {
        StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0)
    }

    #[test]
    fn layers_hide_lock_delete_and_restore() {
        let (_dir, _lib, book) = book();
        let page = book.pages()[0].id.clone();
        let answers = book.add_layer("Answers", None).unwrap();
        assert_eq!(book.layer_infos(&page).len(), 2);
        let editor = book.open_editor(&page).unwrap();
        {
            let mut ed = editor.lock().unwrap();
            ed.set_active_layer(LayerId::parse(&answers.id).unwrap());
            ed.add_stroke(pen(), line(10.0)).unwrap();
        }
        book.set_layer_hidden_on(&answers.id, &page, true).unwrap();
        let info = book
            .layer_infos(&page)
            .into_iter()
            .find(|l| l.id == answers.id)
            .unwrap();
        assert!(info.hidden_on_page && info.visible);
        {
            let ed = editor.lock().unwrap();
            assert!(
                !ed.layer_state(&LayerId::parse(&answers.id).unwrap())
                    .visible
            );
            // The preview leaves the hidden layer out.
            assert!(!ed.svg().contains("data-id=\"s-"));
        }
        let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
        assert!(json.contains(&format!("\"hiddenOn\": [\"{page}\"]")));
        book.set_layer_hidden_on(&answers.id, &page, false).unwrap();
        // Locked layers refuse new ink.
        let mut locked = info.clone();
        locked.locked = true;
        book.update_layer(&locked).unwrap();
        assert!(
            editor
                .lock()
                .unwrap()
                .add_stroke(pen(), line(30.0))
                .is_err()
        );
        book.delete_layer(&answers.id).unwrap();
        let deleted = book
            .layer_infos(&page)
            .into_iter()
            .find(|l| l.id == answers.id)
            .unwrap();
        let at = deleted.deleted_at.unwrap();
        // The active layer falls back to a live one.
        assert_eq!(editor.lock().unwrap().active_layer(), &LayerId::main());
        assert!(book.delete_layer("l-main").is_err());
        assert!(
            book.restore_layer_at(&answers.id, at + 31 * DAY_MS)
                .is_err()
        );
        book.restore_layer_at(&answers.id, at + 29 * DAY_MS)
            .unwrap();
        assert!(
            book.layer_infos(&page)
                .iter()
                .all(|l| l.deleted_at.is_none())
        );
    }

    #[test]
    fn duplicate_and_merge_down() {
        let (_dir, _lib, book) = book();
        let page = book.pages()[0].id.clone();
        let top = book.add_layer("Top", None).unwrap();
        let editor = book.open_editor(&page).unwrap();
        {
            let mut ed = editor.lock().unwrap();
            ed.add_stroke(pen(), line(10.0)).unwrap();
            ed.set_active_layer(LayerId::parse(&top.id).unwrap());
            ed.add_stroke(pen(), line(20.0)).unwrap();
        }
        let copy = book.duplicate_layer(&top.id).unwrap();
        assert_eq!(copy.name, "Top copy");
        assert_eq!(editor.lock().unwrap().strokes().len(), 3);
        book.merge_layer_down(&copy.id).unwrap();
        let ed = editor.lock().unwrap();
        let on_top = ed
            .strokes()
            .iter()
            .filter(|v| v.layer.as_str() == top.id)
            .count();
        assert_eq!(on_top, 2);
        assert!(book.layer_infos(&page).iter().all(|l| l.id != copy.id));
        drop(ed);
        assert!(book.merge_layer_down("l-main").is_err());
    }

    #[test]
    fn page_lock_and_read_mode() {
        let (_dir, _lib, book) = book();
        let page = book.pages()[0].id.clone();
        let editor = book.open_editor(&page).unwrap();
        book.set_page_locked(&page, true).unwrap();
        assert!(book.page_locked(&page));
        assert!(
            editor
                .lock()
                .unwrap()
                .add_stroke(pen(), line(10.0))
                .is_err()
        );
        book.set_page_locked(&page, false).unwrap();
        assert!(editor.lock().unwrap().add_stroke(pen(), line(10.0)).is_ok());
        assert!(!book.open_in_read());
        book.set_open_in_read(true).unwrap();
        assert!(book.open_in_read());
        let json = std::fs::read_to_string(book.dir().join("book.json")).unwrap();
        assert!(json.contains("\"openIn\": \"read\""));
    }

    #[test]
    fn a_notebook_stops_at_64_layers() {
        let (_dir, _lib, book) = book();
        for i in 1..MAX_LAYERS {
            book.add_layer(&format!("Layer {}", i + 1), None).unwrap();
        }
        assert!(book.add_layer("One too many", None).is_err());
    }

    #[test]
    #[ignore = "release timing test: cargo test --release -- --ignored"]
    fn toggling_one_of_64_layers_on_5000_strokes_is_fast() {
        let (_dir, _lib, book) = book();
        let page = book.pages()[0].id.clone();
        let mut layers = vec![LayerId::main()];
        for i in 1..64 {
            let info = book.add_layer(&format!("Layer {i}"), None).unwrap();
            layers.push(LayerId::parse(&info.id).unwrap());
        }
        let editor = book.open_editor(&page).unwrap();
        {
            let mut ed = editor.lock().unwrap();
            let strokes = (0..5000)
                .map(|i| {
                    ed.new_stroke(
                        &layers[i % 64],
                        format!("s{i}"),
                        pen(),
                        line((i % 800) as f64),
                    )
                })
                .collect();
            ed.commit(Vec::new(), strokes);
            ed.save().unwrap();
        }
        let target = layers[17].to_string();
        let mut info = book
            .layer_infos(&page)
            .into_iter()
            .find(|l| l.id == target)
            .unwrap();
        info.visible = false;
        let t = std::time::Instant::now();
        book.update_layer(&info).unwrap();
        let (hidden, drawn) = {
            let ed = editor.lock().unwrap();
            let views = ed.strokes();
            let hidden = !ed.layer_state(&layers[17]).visible;
            let drawn = views
                .iter()
                .filter(|v| ed.layer_state(&v.layer).visible)
                .count();
            (hidden, drawn)
        };
        let ms = t.elapsed().as_millis();
        eprintln!("hide one of 64 layers on a 5,000-stroke page: {ms} ms");
        assert!(hidden);
        assert!(drawn < 5000, "{drawn}");
        assert!(ms < 100, "{ms} ms");
    }
}
