// SPDX-License-Identifier: GPL-3.0-or-later

//! Editing an open page: adding strokes, the erasers (PEN-10), the lasso
//! (PEN-13) and undo and redo (PEN-14), and since M4 objects, layers,
//! shapes and the tidy tools (see the submodules).
//!
//! A [`PageEditor`] keeps every stroke of the page with its outline in
//! memory, and every object as JSON with its view, so the apps get
//! ready-to-draw polygons and hit tests do not decode the CRDT. A spatial
//! index (R-tree) finds what lies near a point or a rectangle, so a
//! whiteboard with hundreds of thousands of strokes stays fast.
//!
//! Every edit is one transaction in the page document and one undo step. A
//! step remembers the strokes and objects before and after, so undo and
//! redo replay it as a diff ([`Page::apply_diff`],
//! [`Page::apply_object_diff`]); only fields that changed are written,
//! which keeps edits from other devices on the same items intact.
//!
//! Strokes and objects share one z-order within a layer (PAG-19). Draw
//! order is: layers by their `order`, then within a layer highlights first
//! (PEN-07), then `z`, then id.

pub mod audio;
pub mod canvas;
pub mod circle;
pub mod erase;
pub mod fill;
pub mod fragment;
pub mod objects;
pub mod pen;
pub mod select;
pub mod tidy;

use std::collections::{HashMap, HashSet};

use rstar::RTree;
use rstar::primitives::{GeomWithData, Rectangle};

use crate::doc::page::Page;
use crate::error::{Error, Result};
use crate::ids::{LayerId, PageId, StrokeId};
use crate::ink::geometry::{self, Transform};
use crate::ink::{InkPoint, Stroke, StrokeStyle, Tool, svg};
use crate::objects::{self as obj, CanvasObject, ObjectJson, ObjectKind};
use crate::util::{now_ms, write_if_changed};

type P = (f64, f64);

/// History above this size (estimated) drops the oldest steps (PEN-14).
const HISTORY_LIMIT: usize = 64 * 1024 * 1024;

/// Share of a stroke's points that must lie inside a lasso (PEN-13
/// "mostly inside").
const LASSO_SHARE: f64 = 0.6;

/// A stroke ready to draw.
#[derive(Clone, Debug, PartialEq)]
pub struct StrokeView {
    pub id: StrokeId,
    pub style: StrokeStyle,
    /// `[min_x, min_y, max_x, max_y]` of the outline, pt.
    pub bbox: [f64; 4],
    /// Closed polygon `x0, y0, x1, y1, ...` in page coordinates (pt), to be
    /// filled with the nonzero rule.
    pub outline: Vec<f32>,
    /// Opacity on top of the color's alpha: the tool's opacity times the
    /// stroke's `opacity`.
    pub opacity: f64,
    /// Layer id (M4).
    pub layer: LayerId,
    /// Order key within the layer, shared with objects (M4).
    pub z: String,
    /// The `shape` field as JSON, for shape handles (PEN-19).
    pub shape: Option<String>,
    /// The inside of a filled shape, to fill before `outline`.
    pub fill_outline: Vec<f32>,
    /// Fill color `#RRGGBBAA` of a filled shape.
    pub fill_color: Option<String>,
    /// Tape pattern (PEN-22).
    pub pattern: Option<String>,
    pub mirror_of: Option<String>,
    pub group: Option<String>,
}

/// What the app has to redraw after an edit, an undo or a redo. Remove the
/// `removed` ids first, then draw `added`: a changed stroke appears in both.
/// The same holds for objects.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct PageChange {
    pub added: Vec<StrokeView>,
    pub removed: Vec<StrokeId>,
    pub added_objects: Vec<CanvasObject>,
    pub removed_objects: Vec<String>,
}

impl PageChange {
    pub fn is_empty(&self) -> bool {
        self.added.is_empty()
            && self.removed.is_empty()
            && self.added_objects.is_empty()
            && self.removed_objects.is_empty()
    }

    /// Adds `later` to this change, as if both were one.
    pub fn merge(&mut self, later: PageChange) {
        for id in later.removed {
            if let Some(i) = self.added.iter().position(|v| v.id == id) {
                self.added.remove(i);
            }
            if !self.removed.contains(&id) {
                self.removed.push(id);
            }
        }
        for id in later.removed_objects {
            if let Some(i) = self.added_objects.iter().position(|v| v.id == id) {
                self.added_objects.remove(i);
            }
            if !self.removed_objects.contains(&id) {
                self.removed_objects.push(id);
            }
        }
        self.added.extend(later.added);
        self.added_objects.extend(later.added_objects);
    }
}

/// A selection: strokes and objects (PEN-13, PAG-19).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Selection {
    pub strokes: Vec<StrokeId>,
    pub objects: Vec<String>,
    /// Locked objects inside the loop that were left out.
    pub locked_skipped: u32,
}

impl Selection {
    pub fn is_empty(&self) -> bool {
        self.strokes.is_empty() && self.objects.is_empty()
    }
}

/// How a layer looks on this page, pushed in by the notebook.
#[derive(Clone, Debug, PartialEq)]
pub struct LayerState {
    pub order: String,
    /// Visible, and not hidden on this page.
    pub visible: bool,
    pub locked: bool,
    pub deleted: bool,
    pub opacity: f64,
}

impl LayerState {
    /// Erasers, the lasso and new ink act on this layer.
    pub fn editable(&self) -> bool {
        self.visible && !self.locked && !self.deleted
    }
}

pub(crate) struct Entry {
    pub(crate) stroke: Stroke,
    pub(crate) view: StrokeView,
    /// Ink of a folded sticky note (PAG-26): drawn by no app (its view has
    /// no outline) and found by no hit test, the lasso or the eraser.
    pub(crate) hidden: bool,
    /// The sampled points after the transform, page coordinates.
    pub(crate) centerline: Vec<P>,
    /// Half the base width after the transform, pt.
    pub(crate) half_width: f64,
}

fn shape_json(stroke: &Stroke) -> Option<String> {
    stroke.shape().map(|m| {
        let mut m = m.clone();
        // The handles sit in the shape's own coordinates; a stroke turned, mirrored or scaled since
        // would show them in the wrong place, so it gets none (shapes.md T11).
        if stroke
            .transform
            .is_some_and(|t| !crate::shapes::handles::is_translation(&t))
        {
            m.insert(
                crate::shapes::handles::TRANSFORMED.into(),
                serde_json::Value::Bool(true),
            );
        }
        serde_json::Value::Object(m).to_string()
    })
}

impl Entry {
    pub(crate) fn new(stroke: Stroke) -> Self {
        let (outline, fill_outline) = match crate::shapes::render::stroke_geometry(&stroke) {
            Some(g) => g,
            None => (
                geometry::outline(&stroke.style, &stroke.points, stroke.transform.as_ref()),
                Vec::new(),
            ),
        };
        let bbox = geometry::bbox_of(&outline)
            .or_else(|| geometry::bbox_of(&fill_outline))
            .unwrap_or([0.0; 4]);
        let xf = stroke.transform.unwrap_or(geometry::IDENTITY);
        let centerline = stroke
            .points
            .iter()
            .map(|p| geometry::apply(&xf, (p.x_pt(), p.y_pt())))
            .collect();
        let half_width = stroke.style.width / 2.0 * geometry::scale_of(&xf);
        let opacity =
            geometry::tool_opacity(&stroke.style.tool) * stroke.style.opacity.unwrap_or(1.0);
        let fill_color = if fill_outline.is_empty() {
            None
        } else {
            stroke.fill().map(str::to_owned)
        };
        let view = StrokeView {
            id: stroke.id.clone(),
            style: stroke.style.clone(),
            bbox,
            outline,
            opacity: opacity.clamp(0.0, 1.0),
            layer: stroke.layer.clone(),
            z: stroke.z.clone(),
            shape: shape_json(&stroke),
            fill_outline,
            fill_color,
            pattern: stroke.pattern().map(str::to_owned),
            mirror_of: stroke.mirror_of().map(str::to_owned),
            group: stroke.group().map(str::to_owned),
        };
        Entry {
            hidden: false,
            stroke,
            view,
            centerline,
            half_width,
        }
    }
}

pub(crate) struct ObjEntry {
    pub(crate) json: ObjectJson,
    pub(crate) view: CanvasObject,
}

/// What the spatial index holds.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub(crate) enum Key {
    Stroke(StrokeId),
    Object(String),
}

type Item = GeomWithData<Rectangle<[f64; 2]>, Key>;

fn item(b: [f64; 4], key: Key) -> Item {
    GeomWithData::new(Rectangle::from_corners([b[0], b[1]], [b[2], b[3]]), key)
}

/// A link between undo steps on two pages (a selection moved to another
/// page is one step, PEN-13).
#[derive(Clone, Debug, PartialEq)]
pub(crate) struct StepLink {
    pub page: PageId,
    pub token: u64,
}

pub(crate) struct Step {
    pub(crate) before: Vec<Stroke>,
    pub(crate) after: Vec<Stroke>,
    pub(crate) obj_before: Vec<ObjectJson>,
    pub(crate) obj_after: Vec<ObjectJson>,
    pub(crate) bytes: usize,
    pub(crate) link: Option<StepLink>,
}

fn stroke_bytes(s: &Stroke) -> usize {
    s.points.len() * std::mem::size_of::<InkPoint>() + 256
}

fn object_bytes(o: &ObjectJson) -> usize {
    serde_json::Value::Object(o.clone()).to_string().len() + 64
}

/// An open page being edited.
pub struct PageEditor {
    page: Page,
    template: String,
    rtl: bool,
    /// Paper color `#RRGGBBAA` when it is not white (flow 2, Templates A1).
    paper_color: Option<String>,
    /// How the page is shown (PAG-28): 0, 90, 180 or 270, for the SVG
    /// preview. The page's own coordinates never turn.
    rotation: u32,
    /// A video playing on the page (PAG-27): new ink is tied to its time.
    pub(crate) video_clock: Option<crate::objects::video::VideoClock>,
    pub(crate) entries: HashMap<StrokeId, Entry>,
    pub(crate) objects: HashMap<String, ObjEntry>,
    index: RTree<Item>,
    layers: HashMap<LayerId, LayerState>,
    active_layer: LayerId,
    /// The page is locked (PAG-20): every edit is refused.
    locked: bool,
    undo: Vec<Step>,
    redo: Vec<Step>,
    history_bytes: usize,
    /// Updates from other devices waiting for
    /// [`PageEditor::take_remote_change`].
    queued: Vec<Vec<u8>>,
    /// Changes made to this page from another page's editor (an undo of a
    /// move between pages), handed out with the remote changes.
    external: PageChange,
    /// Points of strokes before Restyle (PEN-27), while the page is open.
    pub(crate) originals: HashMap<StrokeId, Vec<InkPoint>>,
    /// The text last typed into (object, cell, time), so a run of typing
    /// is one undo step.
    pub(crate) last_typing: Option<(String, Option<String>, i64)>,
    /// The recording new items take their time from (M5).
    pub(crate) audio_source: Option<(crate::audio::Recorder, crate::ids::NotebookId)>,
    /// The tap index over stamped items, built on the first tap after a
    /// change (AUD-02).
    pub(crate) audio_index: Option<crate::audio::HitIndex>,
    /// Version history of the page (ORG-12), when the notebook was opened
    /// through the library.
    versions: Option<std::sync::Arc<crate::history::History>>,
    /// Live math answers of the page (AUD-21), for its SVG export.
    pub(crate) live_math: crate::math::live::EditorState,
}

impl PageEditor {
    /// Wraps an open page. `template` is the page's template name and `rtl`
    /// the notebook's reading direction; both are used for the SVG preview.
    pub fn new(page: Page, template: &str, rtl: bool) -> Self {
        let mut editor = PageEditor {
            page,
            template: template.to_owned(),
            rtl,
            paper_color: None,
            rotation: 0,
            video_clock: None,
            entries: HashMap::new(),
            objects: HashMap::new(),
            index: RTree::new(),
            layers: HashMap::new(),
            active_layer: LayerId::main(),
            locked: false,
            undo: Vec::new(),
            redo: Vec::new(),
            history_bytes: 0,
            queued: Vec::new(),
            external: PageChange::default(),
            originals: HashMap::new(),
            last_typing: None,
            audio_source: None,
            audio_index: None,
            versions: None,
            live_math: Default::default(),
        };
        editor.reload();
        editor
    }

    pub fn page(&self) -> &Page {
        &self.page
    }

    /// Saves versions of this page from now on. A page with content but no
    /// versions gets its first one, so the state before any edit can come
    /// back. An empty page gets it with its first saved edit instead, so
    /// leafing through a long PDF adds no versions.
    pub(crate) fn set_history(&mut self, history: std::sync::Arc<crate::history::History>) {
        if !self.entries.is_empty() || !self.objects.is_empty() {
            // Version history must never keep a page from opening.
            let _ = history.opened_with(&self.doc_id(), || self.page.to_inkj().to_json());
        }
        self.versions = Some(history);
    }

    pub(crate) fn history(&self) -> Option<&std::sync::Arc<crate::history::History>> {
        self.versions.as_ref()
    }

    /// False for a new empty page (a PDF page only turned to): it gets no
    /// versions until something is written on it.
    pub(crate) fn keeps_versions(&self, history: &crate::history::History) -> bool {
        !self.entries.is_empty() || !self.objects.is_empty() || history.has_versions(&self.doc_id())
    }

    /// The page's document id.
    pub(crate) fn doc_id(&self) -> String {
        crate::doc::page::page_doc_id(self.page.id())
    }

    /// Hands a change made outside the app's own calls (a restore) to the
    /// app with the remote changes.
    pub(crate) fn push_external(&mut self, change: PageChange) {
        self.external.merge(change);
    }

    pub fn template(&self) -> &str {
        &self.template
    }

    pub fn set_template(&mut self, template: &str) {
        self.template = template.to_owned();
    }

    /// The lowest point of the visible content, pt from the top; `None`
    /// on an empty page.
    pub fn content_bottom(&self) -> Option<f64> {
        let strokes = self.entries.values().map(|e| e.view.bbox[3]);
        let objects = self.objects().into_iter().map(|o| view_bbox(&o)[3]);
        strokes
            .chain(objects)
            .filter(|v| v.is_finite())
            .reduce(f64::max)
    }

    /// The paper color, `None` for white paper.
    pub fn paper_color(&self) -> Option<&str> {
        self.paper_color.as_deref()
    }

    /// Sets the paper color used by the SVG preview (`None`: white).
    pub fn set_paper_color(&mut self, color: Option<String>) {
        self.paper_color = color;
    }

    /// Sets the reading direction used by the SVG preview (the margin side).
    /// The page's rotation (PAG-28), 0, 90, 180 or 270.
    pub fn rotation(&self) -> u32 {
        self.rotation
    }

    pub fn set_rotation(&mut self, rotation: u32) {
        self.rotation = crate::turn::normalize(f64::from(rotation));
    }

    pub fn set_rtl(&mut self, rtl: bool) {
        self.rtl = rtl;
    }

    pub fn is_rtl(&self) -> bool {
        self.rtl
    }

    /// Sets the layer states of this page (order, visibility on this page,
    /// lock). Layers not listed are editable and drawn by id.
    pub fn set_layers(&mut self, layers: HashMap<LayerId, LayerState>) {
        self.layers = layers;
    }

    pub fn layer_state(&self, id: &LayerId) -> LayerState {
        self.layers.get(id).cloned().unwrap_or(LayerState {
            order: id.to_string(),
            visible: true,
            locked: false,
            deleted: false,
            opacity: 1.0,
        })
    }

    pub(crate) fn editable_layer(&self, id: &LayerId) -> bool {
        self.layer_state(id).editable()
    }

    pub(crate) fn editable_layer_str(&self, id: &str) -> bool {
        self.editable_layer(&LayerId::parse(id).unwrap_or_else(|_| LayerId::main()))
    }

    /// The layer new strokes and objects go into.
    pub fn active_layer(&self) -> &LayerId {
        &self.active_layer
    }

    pub fn set_active_layer(&mut self, id: LayerId) {
        self.active_layer = id;
    }

    /// Locks or unlocks the page for editing (PAG-20).
    pub fn set_locked(&mut self, locked: bool) {
        self.locked = locked;
    }

    pub fn is_locked(&self) -> bool {
        self.locked
    }

    pub(crate) fn check_unlocked(&self) -> Result<()> {
        if self.locked {
            Err(Error::InvalidArgument("the page is locked".into()))
        } else {
            Ok(())
        }
    }

    /// Refuses new ink on a locked or hidden active layer.
    pub(crate) fn check_active_layer(&self) -> Result<()> {
        let state = self.layer_state(&self.active_layer);
        if state.locked {
            return Err(Error::InvalidArgument("the layer is locked".into()));
        }
        if state.deleted {
            return Err(Error::InvalidArgument("the layer is deleted".into()));
        }
        Ok(())
    }

    /// Rebuilds the caches from the document, for example after updates
    /// from another device were applied. Undo history is kept.
    pub fn reload(&mut self) {
        self.audio_index = None;
        self.entries = self
            .page
            .strokes()
            .into_iter()
            .map(|s| (s.id.clone(), Entry::new(s)))
            .collect();
        self.objects = self
            .page
            .objects()
            .into_iter()
            .filter_map(|o| {
                let id = obj::id_of(&o)?.to_owned();
                let view = obj::view(&o);
                Some((id, ObjEntry { json: o, view }))
            })
            .collect();
        let ids: Vec<String> = self
            .objects
            .iter()
            .filter(|(_, o)| o.view.kind == ObjectKind::Connector)
            .map(|(id, _)| id.clone())
            .collect();
        for id in &ids {
            self.refresh_object_view(id);
        }
        self.sync_folded_ink(&mut PageChange::default());
        let mut items: Vec<Item> = self
            .entries
            .values()
            .map(|e| item(e.view.bbox, Key::Stroke(e.stroke.id.clone())))
            .collect();
        items.extend(
            self.objects
                .iter()
                .map(|(id, o)| item(view_bbox(&o.view), Key::Object(id.clone()))),
        );
        self.index = RTree::bulk_load(items);
    }

    pub(crate) fn layer_order(&self, id: &LayerId) -> String {
        self.layers
            .get(id)
            .map(|l| l.order.clone())
            .unwrap_or_else(|| id.to_string())
    }

    /// Draw order of two strokes.
    pub(crate) fn draw_cmp(&self, a: &Stroke, b: &Stroke) -> std::cmp::Ordering {
        let hl = |s: &Stroke| !matches!(s.style.tool, Tool::Highlighter);
        self.layer_order(&a.layer)
            .cmp(&self.layer_order(&b.layer))
            .then_with(|| a.layer.cmp(&b.layer))
            .then_with(|| hl(a).cmp(&hl(b)))
            .then_with(|| a.z.cmp(&b.z))
            .then_with(|| a.id.cmp(&b.id))
    }

    fn sorted(&self) -> Vec<&Entry> {
        let mut list: Vec<&Entry> = self.entries.values().collect();
        list.sort_by(|a, b| self.draw_cmp(&a.stroke, &b.stroke));
        list
    }

    /// Keeps an update from another device (already in the log) until the
    /// app takes it with [`PageEditor::take_remote_change`].
    pub(crate) fn queue_remote(&mut self, update: Vec<u8>) {
        self.queued.push(update);
    }

    pub fn has_remote_change(&self) -> bool {
        !self.queued.is_empty() || !self.external.is_empty()
    }

    /// Applies the updates from other devices received since the last call
    /// and returns what to redraw. Undo history stays; steps that touch
    /// strokes changed meanwhile only change what is still there.
    pub fn take_remote_change(&mut self) -> Result<PageChange> {
        let mut change = std::mem::take(&mut self.external);
        if self.queued.is_empty() {
            return Ok(change);
        }
        for update in std::mem::take(&mut self.queued) {
            self.page.apply_logged(&update)?;
        }
        change.merge(self.diff_after_reload());
        Ok(change)
    }

    /// Reloads from the document and returns what changed.
    pub(crate) fn diff_after_reload(&mut self) -> PageChange {
        let before: HashMap<StrokeId, Stroke> = self
            .entries
            .iter()
            .map(|(id, e)| (id.clone(), e.stroke.clone()))
            .collect();
        let before_objects: HashMap<String, CanvasObject> = self
            .objects
            .iter()
            .map(|(id, o)| (id.clone(), o.view.clone()))
            .collect();
        self.reload();
        let mut change = PageChange::default();
        for (id, old) in &before {
            match self.entries.get(id) {
                Some(e) if &e.stroke == old => {}
                _ => change.removed.push(id.clone()),
            }
        }
        let mut added: Vec<&Entry> = self
            .entries
            .values()
            .filter(|e| before.get(&e.stroke.id) != Some(&e.stroke))
            .collect();
        added.sort_by(|a, b| self.draw_cmp(&a.stroke, &b.stroke));
        change.added = added.into_iter().map(|e| e.view.clone()).collect();
        change.removed.sort();
        for (id, old) in &before_objects {
            match self.objects.get(id) {
                Some(o) if &o.view == old => {}
                _ => change.removed_objects.push(id.clone()),
            }
        }
        let mut added_objects: Vec<CanvasObject> = self
            .objects
            .values()
            .filter(|o| before_objects.get(&o.view.id) != Some(&o.view))
            .map(|o| o.view.clone())
            .collect();
        added_objects.sort_by(|a, b| a.z.cmp(&b.z).then_with(|| a.id.cmp(&b.id)));
        change.added_objects = added_objects;
        self.sync_folded_ink(&mut change);
        change.removed_objects.sort();
        change
    }

    /// Every stroke, in draw order.
    pub fn strokes(&self) -> Vec<StrokeView> {
        self.sorted().into_iter().map(|e| e.view.clone()).collect()
    }

    pub fn stroke(&self, id: &StrokeId) -> Option<&Stroke> {
        self.entries.get(id).map(|e| &e.stroke)
    }

    pub(crate) fn object_layer(&self, o: &CanvasObject) -> LayerId {
        LayerId::parse(&o.layer).unwrap_or_else(|_| LayerId::main())
    }

    /// Every object, in draw order (layer, `z`, id).
    pub fn objects(&self) -> Vec<CanvasObject> {
        let mut list: Vec<&ObjEntry> = self.objects.values().collect();
        list.sort_by(|a, b| {
            self.layer_order(&self.object_layer(&a.view))
                .cmp(&self.layer_order(&self.object_layer(&b.view)))
                .then_with(|| a.view.z.cmp(&b.view.z))
                .then_with(|| a.view.id.cmp(&b.view.id))
        });
        list.into_iter().map(|o| o.view.clone()).collect()
    }

    pub fn object(&self, id: &str) -> Option<&ObjectJson> {
        self.objects.get(id).map(|o| &o.json)
    }

    /// Keys of the strokes and objects whose box comes within `margin` of
    /// `bbox`.
    pub(crate) fn keys_near(&self, bbox: [f64; 4], margin: f64) -> Vec<Key> {
        let env = rstar::AABB::from_corners(
            [bbox[0] - margin, bbox[1] - margin],
            [bbox[2] + margin, bbox[3] + margin],
        );
        self.index
            .locate_in_envelope_intersecting(env)
            .map(|i| i.data.clone())
            .collect()
    }

    /// Strokes whose box comes within `margin` of `bbox`, in draw order.
    pub(crate) fn near(&self, bbox: [f64; 4], margin: f64) -> Vec<&Entry> {
        let mut list: Vec<&Entry> = self
            .keys_near(bbox, margin)
            .into_iter()
            .filter_map(|k| match k {
                Key::Stroke(id) => self.entries.get(&id),
                Key::Object(_) => None,
            })
            .filter(|e| !e.hidden)
            .collect();
        list.sort_by(|a, b| self.draw_cmp(&a.stroke, &b.stroke));
        list
    }

    /// Objects whose box comes within `margin` of `bbox`, by `z`.
    pub(crate) fn objects_near(&self, bbox: [f64; 4], margin: f64) -> Vec<&ObjEntry> {
        let mut list: Vec<&ObjEntry> = self
            .keys_near(bbox, margin)
            .into_iter()
            .filter_map(|k| match k {
                Key::Object(id) => self.objects.get(&id),
                Key::Stroke(_) => None,
            })
            .collect();
        list.sort_by(|a, b| {
            a.view
                .z
                .cmp(&b.view.z)
                .then_with(|| a.view.id.cmp(&b.view.id))
        });
        list
    }

    /// Strokes whose outline box meets `rect` (`[x0, y0, x1, y1]`), in draw
    /// order.
    pub fn strokes_in(&self, rect: [f64; 4]) -> Vec<StrokeView> {
        self.near(rect, 0.0)
            .into_iter()
            .map(|e| e.view.clone())
            .collect()
    }

    /// Objects whose box meets `rect`.
    pub fn objects_in(&self, rect: [f64; 4]) -> Vec<CanvasObject> {
        self.objects_near(rect, 0.0)
            .into_iter()
            .map(|o| o.view.clone())
            .collect()
    }

    /// The `z` key for a new item on top of `layer`.
    /// A key above everything on `layer`, malformed keys too: the apps
    /// draw in byte order of whatever key an item carries, so a new stroke
    /// keyed after the well-formed ones only could end up under text boxes
    /// with older keys (#169).
    pub(crate) fn top_z(&self, layer: &LayerId) -> Result<String> {
        let top_stroke = self
            .entries
            .values()
            .filter(|e| &e.stroke.layer == layer && !e.stroke.z.is_empty())
            .map(|e| e.stroke.z.as_str())
            .max();
        let top_object = self
            .objects
            .values()
            .filter(|o| o.view.layer == layer.as_str() && !o.view.z.is_empty())
            .map(|o| o.view.z.as_str())
            .max();
        let top = top_stroke.max(top_object);
        top.map_or_else(|| crate::order::key_after(None), crate::order::key_above)
            .or_else(|_| {
                // Nothing well formed sorts after this key: after the
                // well-formed ones, as before.
                let valid = self
                    .entries
                    .values()
                    .filter(|e| &e.stroke.layer == layer)
                    .map(|e| e.stroke.z.as_str())
                    .chain(
                        self.objects
                            .values()
                            .filter(|o| o.view.layer == layer.as_str())
                            .map(|o| o.view.z.as_str()),
                    )
                    .filter(|z| crate::order::is_valid_key(z))
                    .max();
                crate::order::key_after(valid)
            })
            .map_err(|e| Error::InvalidArgument(e.to_string()))
    }

    /// A new stroke on `layer` with order key `z`, not yet committed.
    pub(crate) fn new_stroke(
        &self,
        layer: &LayerId,
        z: String,
        style: StrokeStyle,
        points: Vec<InkPoint>,
    ) -> Stroke {
        Stroke {
            id: StrokeId::generate(),
            layer: layer.clone(),
            z,
            style,
            created: now_ms(),
            author: self.page.author(),
            transform: None,
            points,
            extra: serde_json::Map::new(),
        }
    }

    pub(crate) fn check_stroke_input(style: &StrokeStyle, points: &[InkPoint]) -> Result<()> {
        if points.is_empty() {
            return Err(Error::InvalidArgument(
                "a stroke needs at least one point".into(),
            ));
        }
        if !(style.width.is_finite() && style.width > 0.0) {
            return Err(Error::InvalidArgument(
                "stroke width must be positive".into(),
            ));
        }
        Ok(())
    }

    /// Adds a committed stroke on top of the active layer. One undo step.
    pub fn add_stroke(&mut self, style: StrokeStyle, points: Vec<InkPoint>) -> Result<StrokeView> {
        Self::check_stroke_input(&style, &points)?;
        self.check_unlocked()?;
        self.check_active_layer()?;
        let layer = self.active_layer.clone();
        let z = self.top_z(&layer)?;
        let mut stroke = self.new_stroke(&layer, z, style, points);
        self.stamp_stroke(&mut stroke);
        let id = stroke.id.clone();
        self.commit(Vec::new(), vec![stroke]);
        Ok(self.entries[&id].view.clone())
    }

    /// Whole-stroke eraser: removes every stroke the eraser path (with
    /// radius `radius`, pt) touches. One undo step.
    pub fn erase_strokes_at(&mut self, path: &[P], radius: f64) -> PageChange {
        self.erase_strokes_filtered(path, radius, &erase::EraseFilter::default())
    }

    /// Precise eraser: cuts away the parts of strokes whose centerline
    /// passes within `radius` of the eraser path. A stroke cut through the
    /// middle becomes two strokes with the same style and times, each with
    /// a `from` field holding the old id. One undo step.
    pub fn erase_partial(&mut self, path: &[P], radius: f64) -> PageChange {
        self.erase_partial_filtered(path, radius, &erase::EraseFilter::default())
    }

    /// Ids of the strokes mostly inside the lasso polygon (page
    /// coordinates): at least 60 % of their points. In draw order.
    pub fn select_lasso(&self, polygon: &[P]) -> Vec<StrokeId> {
        let Some(bbox) = points_bbox(polygon) else {
            return Vec::new();
        };
        if polygon.len() < 3 {
            return Vec::new();
        }
        self.near(bbox, 0.0)
            .into_iter()
            .filter(|e| self.editable_layer(&e.stroke.layer))
            .filter(|e| {
                let n = e.centerline.len();
                let inside = e
                    .centerline
                    .iter()
                    .filter(|p| geometry::point_in_polygon(**p, polygon))
                    .count();
                n > 0 && inside as f64 >= LASSO_SHARE * n as f64
            })
            .map(|e| e.stroke.id.clone())
            .collect()
    }

    /// Applies `m` on top of each stroke's transform (lasso move, scale).
    /// Call it once per gesture: each call is one undo step.
    pub fn transform(&mut self, ids: &[StrokeId], m: &Transform) -> PageChange {
        let sel = Selection {
            strokes: ids.to_vec(),
            ..Selection::default()
        };
        self.transform_items(&sel, m)
    }

    /// Deletes strokes (lasso delete). One undo step.
    pub fn delete(&mut self, ids: &[StrokeId]) -> PageChange {
        let sel = Selection {
            strokes: ids.to_vec(),
            ..Selection::default()
        };
        self.delete_items(&sel)
    }

    /// Deletes strokes and objects. Locked objects stay. One undo step.
    pub fn delete_items(&mut self, sel: &Selection) -> PageChange {
        if self.locked {
            return PageChange::default();
        }
        let before = sel
            .strokes
            .iter()
            .filter_map(|id| self.entries.get(id).map(|e| e.stroke.clone()))
            .collect();
        let obj_before: Vec<ObjectJson> = sel
            .objects
            .iter()
            .filter_map(|id| self.objects.get(id))
            .filter(|o| !obj::is_locked(&o.json))
            .map(|o| o.json.clone())
            .collect();
        // A sticky note's ink goes with it (PAG-26).
        let mut before: Vec<Stroke> = before;
        let notes: std::collections::HashSet<String> = obj_before
            .iter()
            .filter(|o| ObjectKind::of(o) == ObjectKind::Sticky)
            .filter_map(|o| obj::id_of(o).map(str::to_owned))
            .collect();
        for s in self.anchored_to(&notes) {
            if !before.iter().any(|b| b.id == s.id) {
                before.push(s);
            }
        }
        self.commit_all(before, Vec::new(), obj_before, Vec::new())
    }

    pub fn can_undo(&self) -> bool {
        !self.undo.is_empty()
    }

    pub fn can_redo(&self) -> bool {
        !self.redo.is_empty()
    }

    pub fn undo(&mut self) -> PageChange {
        self.undo_step().0
    }

    pub fn redo(&mut self) -> PageChange {
        self.redo_step().0
    }

    /// Undoes the last step; also returns its link to a step on another
    /// page, which the caller undoes there.
    pub(crate) fn undo_step(&mut self) -> (PageChange, Option<StepLink>) {
        let Some(step) = self.undo.pop() else {
            return (PageChange::default(), None);
        };
        let change = self.apply(&step.after, &step.before, &step.obj_after, &step.obj_before);
        self.history_bytes -= step.bytes;
        let link = step.link.clone();
        self.redo.push(step);
        (change, link)
    }

    pub(crate) fn redo_step(&mut self) -> (PageChange, Option<StepLink>) {
        let Some(step) = self.redo.pop() else {
            return (PageChange::default(), None);
        };
        let change = self.apply(&step.before, &step.after, &step.obj_before, &step.obj_after);
        self.history_bytes += step.bytes;
        let link = step.link.clone();
        self.undo.push(step);
        (change, link)
    }

    /// Undoes (or redoes) the step with `token` wherever it is in the
    /// history: the other half of a move between pages. The change is
    /// handed out with [`PageEditor::take_remote_change`].
    pub(crate) fn replay_linked(&mut self, token: u64, undo: bool) {
        let stack = if undo { &mut self.undo } else { &mut self.redo };
        let Some(i) = stack
            .iter()
            .position(|s| s.link.as_ref().is_some_and(|l| l.token == token))
        else {
            return;
        };
        let step = stack.remove(i);
        let change = if undo {
            self.history_bytes -= step.bytes;
            self.apply(&step.after, &step.before, &step.obj_after, &step.obj_before)
        } else {
            self.history_bytes += step.bytes;
            self.apply(&step.before, &step.after, &step.obj_before, &step.obj_after)
        };
        if undo {
            self.redo.push(step);
        } else {
            self.undo.push(step);
        }
        self.external.merge(change);
    }

    /// Applies a stroke edit and records it as one undo step.
    pub(crate) fn commit(&mut self, before: Vec<Stroke>, after: Vec<Stroke>) -> PageChange {
        self.commit_all(before, after, Vec::new(), Vec::new())
    }

    /// Applies an edit of strokes and objects and records it as one undo
    /// step.
    pub(crate) fn commit_all(
        &mut self,
        before: Vec<Stroke>,
        after: Vec<Stroke>,
        obj_before: Vec<ObjectJson>,
        obj_after: Vec<ObjectJson>,
    ) -> PageChange {
        self.commit_linked(before, after, obj_before, obj_after, None)
    }

    pub(crate) fn commit_linked(
        &mut self,
        before: Vec<Stroke>,
        after: Vec<Stroke>,
        obj_before: Vec<ObjectJson>,
        obj_after: Vec<ObjectJson>,
        link: Option<StepLink>,
    ) -> PageChange {
        if before.is_empty() && after.is_empty() && obj_before.is_empty() && obj_after.is_empty() {
            return PageChange::default();
        }
        if self.locked {
            return PageChange::default();
        }
        if let Some(history) = &self.versions {
            let kept: HashSet<&StrokeId> = after.iter().map(|s| &s.id).collect();
            let erased = before.iter().filter(|s| !kept.contains(&s.id)).count();
            if erased > crate::history::LARGE_ERASE {
                // Before a large erase: the page as it was can come back.
                let _ = history.checkpoint(
                    &self.doc_id(),
                    &self.page.to_inkj().to_json(),
                    crate::history::VersionReason::BeforeChange,
                );
            }
        }
        let change = self.apply(&before, &after, &obj_before, &obj_after);
        let bytes = before.iter().chain(&after).map(stroke_bytes).sum::<usize>()
            + obj_before
                .iter()
                .chain(&obj_after)
                .map(object_bytes)
                .sum::<usize>();
        self.undo.push(Step {
            before,
            after,
            obj_before,
            obj_after,
            bytes,
            link,
        });
        self.history_bytes += bytes;
        self.redo.clear();
        while self.history_bytes > HISTORY_LIMIT && self.undo.len() > 1 {
            let old = self.undo.remove(0);
            self.history_bytes -= old.bytes;
        }
        change
    }

    fn index_remove(&mut self, key: Key) {
        let bbox = match &key {
            Key::Stroke(id) => self.entries.get(id).map(|e| e.view.bbox),
            Key::Object(id) => self.objects.get(id).map(|o| view_bbox(&o.view)),
        };
        if let Some(b) = bbox {
            self.index.remove(&item(b, key));
        }
    }

    fn apply(
        &mut self,
        from: &[Stroke],
        to: &[Stroke],
        obj_from: &[ObjectJson],
        obj_to: &[ObjectJson],
    ) -> PageChange {
        self.audio_index = None;
        if !from.is_empty() || !to.is_empty() {
            self.page.apply_diff(from, to);
        }
        if !obj_from.is_empty() || !obj_to.is_empty() {
            self.page.apply_object_diff(obj_from, obj_to);
        }
        let mut change = PageChange::default();
        let mut touched: HashSet<String> = HashSet::new();
        for s in from {
            self.index_remove(Key::Stroke(s.id.clone()));
            if self.entries.remove(&s.id).is_some() {
                change.removed.push(s.id.clone());
                touched.insert(s.id.to_string());
            }
        }
        // A step undone after another device erased the stroke: the
        // document did not bring it back, so neither does the cache.
        let mut added: Vec<&Stroke> = to
            .iter()
            .filter(|s| from.iter().all(|f| f.id != s.id) || self.page.stroke(&s.id).is_some())
            .collect();
        added.sort_by(|a, b| self.draw_cmp(a, b));
        let added: Vec<Stroke> = added.into_iter().cloned().collect();
        for s in added {
            let entry = Entry::new(s);
            change.added.push(entry.view.clone());
            touched.insert(entry.stroke.id.to_string());
            self.index
                .insert(item(entry.view.bbox, Key::Stroke(entry.stroke.id.clone())));
            self.entries.insert(entry.stroke.id.clone(), entry);
        }
        let mut objects_out: HashSet<String> = HashSet::new();
        for o in obj_from {
            let Some(id) = obj::id_of(o) else { continue };
            self.index_remove(Key::Object(id.to_owned()));
            if self.objects.remove(id).is_some() {
                change.removed_objects.push(id.to_owned());
                touched.insert(id.to_owned());
                objects_out.insert(id.to_owned());
            }
        }
        let mut objects_in: HashSet<String> = HashSet::new();
        for o in obj_to {
            let Some(id) = obj::id_of(o) else { continue };
            let in_both = obj_from.iter().any(|f| obj::id_of(f) == Some(id));
            if in_both && !self.page.has_object(id) {
                continue;
            }
            self.objects.insert(
                id.to_owned(),
                ObjEntry {
                    json: o.clone(),
                    view: obj::view(o),
                },
            );
            touched.insert(id.to_owned());
            objects_in.insert(id.to_owned());
        }
        // Connectors follow what they are attached to.
        let connectors: Vec<String> = self
            .objects
            .iter()
            .filter(|(id, o)| {
                o.view.kind == ObjectKind::Connector
                    && !objects_in.contains(*id)
                    && crate::diagram::ends(&o.json)
                        .iter()
                        .any(|e| e.as_deref().is_some_and(|t| touched.contains(t)))
            })
            .map(|(id, _)| id.clone())
            .collect();
        for id in &connectors {
            self.index_remove(Key::Object(id.clone()));
            if !change.removed_objects.contains(id) {
                change.removed_objects.push(id.clone());
            }
        }
        let mut refresh: Vec<String> = objects_in.into_iter().collect();
        refresh.extend(connectors);
        refresh.sort();
        refresh.dedup();
        // Connectors last, so their ends see the moved objects.
        refresh.sort_by_key(|id| {
            self.objects
                .get(id)
                .is_some_and(|o| o.view.kind == ObjectKind::Connector)
        });
        let mut added_objects = Vec::new();
        for id in &refresh {
            self.refresh_object_view(id);
            if let Some(o) = self.objects.get(id) {
                self.index
                    .insert(item(view_bbox(&o.view), Key::Object(id.clone())));
                added_objects.push(o.view.clone());
            }
        }
        added_objects.sort_by(|a, b| a.z.cmp(&b.z).then_with(|| a.id.cmp(&b.id)));
        change.added_objects = added_objects;
        self.sync_folded_ink(&mut change);
        change
    }

    /// Recomputes an object's view (connector routes depend on other
    /// items). The index is updated by the caller.
    pub(crate) fn refresh_object_view(&mut self, id: &str) {
        let Some(o) = self.objects.get(id) else {
            return;
        };
        let mut view = obj::view(&o.json);
        if view.kind == ObjectKind::Connector {
            let json = o.json.clone();
            if let Some(route) =
                crate::diagram::route(&json, &|target, anchor| self.anchor_point(target, anchor))
            {
                let mut full = json.clone();
                full.insert(
                    "line".into(),
                    serde_json::Value::Array(
                        route
                            .centerline
                            .iter()
                            .flat_map(|p| [obj::num(p.0), obj::num(p.1)])
                            .collect(),
                    ),
                );
                view.json = serde_json::Value::Object(full).to_string();
                if let Some(b) = geometry::bbox_of(&route.outline) {
                    view.x = b[0];
                    view.y = b[1];
                    view.w = b[2] - b[0];
                    view.h = b[3] - b[1];
                }
                view.path = route.outline;
            }
        }
        if let Some(o) = self.objects.get_mut(id) {
            o.view = view;
        }
    }

    /// Where an anchor of a stroke or object is, page coordinates.
    pub(crate) fn anchor_point(&self, target: &str, anchor: &str) -> Option<P> {
        self.anchors_of(target)
            .into_iter()
            .find(|(name, _)| name == anchor)
            .map(|(_, p)| p)
    }

    /// The anchors (side midpoints, corners, center) of a stroke or object.
    pub fn anchors_of(&self, target: &str) -> Vec<(String, P)> {
        if let Some(o) = self.objects.get(target) {
            if o.view.kind == ObjectKind::Connector {
                return Vec::new();
            }
            return crate::diagram::anchors(&obj::corners(&o.json));
        }
        if let Ok(id) = StrokeId::parse(target)
            && let Some(e) = self.entries.get(&id)
        {
            return crate::diagram::anchors(&crate::shapes::render::stroke_corners(
                &e.stroke,
                e.view.bbox,
            ));
        }
        Vec::new()
    }

    /// The strokes in draw order on visible layers, for previews and
    /// export.
    /// Hides the ink of folded sticky notes and shows that of open ones
    /// (PAG-26). Ink whose state changed is redrawn through `change`.
    pub(crate) fn sync_folded_ink(&mut self, change: &mut PageChange) {
        let folded: HashSet<String> = self
            .objects
            .iter()
            .filter(|(_, o)| o.view.kind == ObjectKind::Sticky && obj::sticky::is_folded(&o.json))
            .map(|(id, _)| id.clone())
            .collect();
        let flip: Vec<StrokeId> = self
            .entries
            .values()
            .filter(|e| {
                let hide = e.stroke.anchor().is_some_and(|(o, _)| folded.contains(o));
                hide != e.hidden
            })
            .map(|e| e.stroke.id.clone())
            .collect();
        for id in flip {
            let Some(e) = self.entries.get_mut(&id) else {
                continue;
            };
            if e.hidden {
                let fresh = Entry::new(e.stroke.clone());
                *e = fresh;
            } else {
                e.hidden = true;
                e.view.outline = Vec::new();
                e.view.fill_outline = Vec::new();
                e.view.opacity = 0.0;
            }
            let view = e.view.clone();
            if !change.removed.contains(&id) {
                change.removed.push(id.clone());
            }
            change.added.retain(|v| v.id != id);
            change.added.push(view);
        }
    }

    /// A stroke's view with a folded note's ink shown: what the SVG preview
    /// and the PDF export draw (PAG-26: they show every note open).
    pub(crate) fn unfolded_view(&self, e: &Entry) -> StrokeView {
        if e.hidden {
            Entry::new(e.stroke.clone()).view
        } else {
            e.view.clone()
        }
    }

    /// Every stroke with every note open, in draw order (the PDF export).
    pub fn strokes_unfolded(&self) -> Vec<StrokeView> {
        self.sorted()
            .into_iter()
            .map(|e| self.unfolded_view(e))
            .collect()
    }

    pub(crate) fn visible_strokes(&self) -> Vec<StrokeView> {
        self.sorted()
            .into_iter()
            .filter(|e| {
                let l = self.layer_state(&e.stroke.layer);
                l.visible && !l.deleted
            })
            .map(|e| self.unfolded_view(e))
            .collect()
    }

    pub(crate) fn visible_objects(&self) -> Vec<CanvasObject> {
        self.objects()
            .into_iter()
            .filter(|o| {
                let l = self.layer_state(&self.object_layer(o));
                l.visible && !l.deleted
            })
            .collect()
    }

    /// The SVG preview of the page as it is now: visible layers only.
    pub fn svg(&self) -> String {
        self.svg_snapshot().render()
    }

    /// The page as an SVG for an image export: the chosen `layers` (empty:
    /// the visible ones), with tape or without, and with the page template
    /// or on white, as the PDF export chooses them (`PdfOptions`).
    pub(crate) fn export_svg(&self, layers: &[LayerId], tape: bool, template: bool) -> String {
        let mut snap = self.svg_snapshot();
        let layer_ok = |layer: &LayerId| {
            let state = self.layer_state(layer);
            if layers.is_empty() {
                state.visible && !state.deleted
            } else {
                layers.contains(layer) && !state.deleted
            }
        };
        snap.views = self
            .sorted()
            .into_iter()
            .filter(|e| layer_ok(&e.stroke.layer))
            .filter(|e| {
                tape || crate::edit::erase::kind_of(&e.stroke)
                    != crate::edit::erase::StrokeKind::Tape
            })
            .map(|e| self.unfolded_view(e))
            .collect();
        snap.objects = self
            .objects()
            .into_iter()
            .filter(|o| layer_ok(&self.object_layer(o)))
            .collect();
        snap.order = self.draw_order_indices(&snap.views, &snap.objects);
        if !template {
            snap.template = String::new();
        }
        snap.render()
    }

    /// What the SVG preview is drawn from, owned: taken while the editor is held, drawn after it is let
    /// go, so a pen-up never waits for the preview to be written (#182).
    pub(crate) fn svg_snapshot(&self) -> SvgSnapshot {
        let views = self.visible_strokes();
        let objects = self.visible_objects();
        let (width, height) = match (self.page.width(), self.page.height()) {
            (Some(w), Some(h)) => (w, h),
            (w, h) => {
                // Infinite in some direction: fit the content.
                let mut max = (0.0f64, 0.0f64);
                for v in &views {
                    max = (max.0.max(v.bbox[2]), max.1.max(v.bbox[3]));
                }
                for o in &objects {
                    max = (max.0.max(o.x + o.w), max.1.max(o.y + o.h.max(0.0)));
                }
                (
                    w.unwrap_or(max.0.max(595.28)),
                    h.unwrap_or(max.1.max(841.89)),
                )
            }
        };
        let order = self.draw_order_indices(&views, &objects);
        SvgSnapshot {
            width,
            height,
            template: self.template.clone(),
            rtl: self.rtl,
            paper_color: self.paper_color.clone(),
            views,
            objects,
            order,
            live_math: self.live_math.svg.clone(),
            rotation: self.rotation,
        }
    }

    /// Strokes and objects in one draw order: layers by order, then
    /// highlights, then `z` and id.
    pub(crate) fn draw_order<'a>(
        &self,
        views: &'a [StrokeView],
        objects: &'a [CanvasObject],
    ) -> Vec<svg::Drawable<'a>> {
        self.draw_order_indices(views, objects)
            .into_iter()
            .map(|(stroke, i)| {
                if stroke {
                    svg::Drawable::Stroke(&views[i])
                } else {
                    svg::Drawable::Object(&objects[i])
                }
            })
            .collect()
    }

    /// [`PageEditor::draw_order`] as indices: a stroke (`true`) or an object, by position.
    pub(crate) fn draw_order_indices(
        &self,
        views: &[StrokeView],
        objects: &[CanvasObject],
    ) -> Vec<(bool, usize)> {
        #[allow(clippy::type_complexity)]
        // Rank within a layer: fills (PEN-32), then highlights, then the
        // rest by `z`.
        let mut keyed: Vec<((String, String, u8, &str, &str), (bool, usize))> =
            Vec::with_capacity(views.len() + objects.len());
        for (i, v) in views.iter().enumerate() {
            let hl = if matches!(v.style.tool, Tool::Highlighter) {
                1
            } else {
                2
            };
            keyed.push((
                (
                    self.layer_order(&v.layer),
                    v.layer.to_string(),
                    hl,
                    v.z.as_str(),
                    v.id.as_str(),
                ),
                (true, i),
            ));
        }
        for (i, o) in objects.iter().enumerate() {
            let layer = self.object_layer(o);
            keyed.push((
                (
                    self.layer_order(&layer),
                    layer.to_string(),
                    if o.kind == ObjectKind::Fill { 0 } else { 2 },
                    o.z.as_str(),
                    o.id.as_str(),
                ),
                (false, i),
            ));
        }
        keyed.sort_by(|a, b| a.0.cmp(&b.0));
        keyed.into_iter().map(|(_, d)| d).collect()
    }

    /// Writes the page to the log, then the `.inkj` file and the SVG
    /// preview next to it, each only when its content changed.
    pub fn save(&self) -> Result<()> {
        self.begin_save().write()
    }

    /// The part of [`PageEditor::save`] that needs the editor: the new edits, the page and its preview
    /// are taken. [`PendingSave::write`] then writes them without it, so a pen-up on another thread does
    /// not wait for the files (#182: on a full page the whole save held the editor about 15 to 19 ms,
    /// the copies take about 1 ms).
    pub fn begin_save(&self) -> PendingSave {
        // Only a save with new edits counts for version history: apps also
        // save pages that were only looked at.
        let edited = self.page.has_unsaved_changes();
        let (path, inkj, flush, log) = self.page.begin_save();
        let history = match &self.versions {
            Some(history) if edited && self.keeps_versions(history) => {
                Some((history.clone(), self.doc_id()))
            }
            _ => None,
        };
        PendingSave {
            svg_path: svg_path(&path),
            path,
            inkj,
            flush,
            log,
            history,
            svg: self.svg_snapshot(),
        }
    }

    /// Writes only the SVG preview, when its content changed.
    pub fn write_svg(&self) -> Result<()> {
        write_if_changed(&svg_path(&self.page.path()), self.svg().as_bytes())?;
        Ok(())
    }
}

pub(crate) fn view_bbox(v: &CanvasObject) -> [f64; 4] {
    let h = v.h.max(0.0);
    if v.rot == 0.0 || v.kind == ObjectKind::Connector {
        return [v.x, v.y, v.x + v.w, v.y + h];
    }
    // Rotated: a box around every turn of the object.
    let c = (v.x + v.w / 2.0, v.y + h / 2.0);
    let r = v.w.hypot(h) / 2.0;
    [c.0 - r, c.1 - r, c.0 + r, c.1 + r]
}

/// The SVG preview path for a page file (`<page-id>.svg`).
pub fn svg_path(inkj: &std::path::Path) -> std::path::PathBuf {
    inkj.with_extension("svg")
}

pub(crate) fn points_bbox(points: &[P]) -> Option<[f64; 4]> {
    let (&first, rest) = points.split_first()?;
    let mut b = [first.0, first.1, first.0, first.1];
    for p in rest {
        b[0] = b[0].min(p.0);
        b[1] = b[1].min(p.1);
        b[2] = b[2].max(p.0);
        b[3] = b[3].max(p.1);
    }
    b.iter().all(|v| v.is_finite()).then_some(b)
}

fn lerp_i(a: i32, b: i32, t: f64) -> i32 {
    (f64::from(a) + (f64::from(b) - f64::from(a)) * t).round() as i32
}

/// A point between two points of a stroke. Position, time and known
/// pressure and altitude are interpolated; angles that wrap, and channels
/// unknown on either side, take the nearer point's value.
pub(crate) fn interpolate(a: &InkPoint, b: &InkPoint, t: f64) -> InkPoint {
    let near = if t < 0.5 { a } else { b };
    let both = |x: i32, y: i32| x >= 0 && y >= 0;
    InkPoint {
        x: lerp_i(a.x, b.x, t),
        y: lerp_i(a.y, b.y, t),
        pressure: if both(a.pressure, b.pressure) {
            lerp_i(a.pressure, b.pressure, t)
        } else {
            near.pressure
        },
        altitude: if both(a.altitude, b.altitude) {
            lerp_i(a.altitude, b.altitude, t)
        } else {
            near.altitude
        },
        azimuth: near.azimuth,
        t: lerp_i(a.t, b.t, t),
        roll: near.roll,
    }
}

/// Cuts a stroke with an eraser path. Returns `None` when the eraser does
/// not touch the stroke, otherwise the remaining pieces (possibly none).
/// `centerline` is `points` in page coordinates; cuts are found there, and
/// the cut points are interpolated in the stroke's own coordinates with the
/// same parameter (an affine transform keeps ratios along a segment).
pub(crate) fn cut(
    points: &[InkPoint],
    centerline: &[P],
    eraser: &[P],
    radius: f64,
) -> Option<Vec<Vec<InkPoint>>> {
    let n = points.len();
    if n == 0 {
        return None;
    }
    if n == 1 {
        return (geometry::polyline_distance(centerline[0], eraser) < radius).then(Vec::new);
    }
    let eraser_segments: Vec<(P, P)> = if eraser.len() == 1 {
        vec![(eraser[0], eraser[0])]
    } else {
        eraser.windows(2).map(|w| (w[0], w[1])).collect()
    };
    // Erased intervals along the stroke, as s = segment index + t.
    let mut erased: Vec<(f64, f64)> = Vec::new();
    for j in 0..n - 1 {
        let (a, b) = (centerline[j], centerline[j + 1]);
        for &(c, d) in &eraser_segments {
            // Cheap rejection before the exact test.
            let lo = (a.0.min(b.0) - radius, a.1.min(b.1) - radius);
            let hi = (a.0.max(b.0) + radius, a.1.max(b.1) + radius);
            if c.0.max(d.0) < lo.0
                || c.0.min(d.0) > hi.0
                || c.1.max(d.1) < lo.1
                || c.1.min(d.1) > hi.1
            {
                continue;
            }
            if let Some((t0, t1)) = geometry::segment_cut(a, b, c, d, radius) {
                erased.push((j as f64 + t0, j as f64 + t1));
            }
        }
    }
    if erased.is_empty() {
        return None;
    }
    erased.sort_by(|a, b| a.0.total_cmp(&b.0));
    let mut merged: Vec<(f64, f64)> = Vec::new();
    for iv in erased {
        match merged.last_mut() {
            Some(last) if iv.0 <= last.1 + 1e-9 => last.1 = last.1.max(iv.1),
            _ => merged.push(iv),
        }
    }
    let end = (n - 1) as f64;
    let mut kept = Vec::new();
    let mut start = 0.0;
    for (e0, e1) in merged {
        if e0 > start + 1e-6 {
            kept.push((start, e0));
        }
        start = start.max(e1);
    }
    if end > start + 1e-6 {
        kept.push((start, end));
    }
    let at = |s: f64| -> InkPoint {
        let j = (s.floor() as usize).min(n - 1);
        let t = s - j as f64;
        if t < 1e-9 || j + 1 >= n {
            points[j]
        } else {
            interpolate(&points[j], &points[j + 1], t)
        }
    };
    let pieces = kept
        .into_iter()
        .map(|(s0, s1)| {
            let mut piece = vec![at(s0)];
            let first_inner = s0.floor() as usize + 1;
            for (j, p) in points.iter().enumerate().skip(first_inner) {
                if (j as f64) >= s1 - 1e-9 {
                    break;
                }
                piece.push(*p);
            }
            piece.push(at(s1));
            piece.dedup_by(|a, b| a.x == b.x && a.y == b.y);
            piece
        })
        .filter(|p| p.len() >= 2)
        .collect();
    Some(pieces)
}

/// The SVG preview's input, owned (see [`PageEditor::svg_snapshot`]).
pub(crate) struct SvgSnapshot {
    width: f64,
    height: f64,
    template: String,
    rtl: bool,
    paper_color: Option<String>,
    views: Vec<StrokeView>,
    objects: Vec<CanvasObject>,
    /// The draw order: a stroke (`true`) or an object, by index.
    order: Vec<(bool, usize)>,
    live_math: String,
    rotation: u32,
}

impl SvgSnapshot {
    pub(crate) fn render(&self) -> String {
        let items: Vec<svg::Drawable> = self
            .order
            .iter()
            .map(|&(stroke, i)| {
                if stroke {
                    svg::Drawable::Stroke(&self.views[i])
                } else {
                    svg::Drawable::Object(&self.objects[i])
                }
            })
            .collect();
        let page = svg::page_svg_on_paper(
            self.width,
            self.height,
            &self.template,
            self.rtl,
            self.paper_color.as_deref(),
            &items,
        );
        let page = crate::math::live::with_overlay(page, &self.live_math);
        crate::turn::turn_svg(page, self.rotation, self.width, self.height)
    }
}

/// A save taken by [`PageEditor::begin_save`], written without the editor.
pub struct PendingSave {
    path: std::path::PathBuf,
    inkj: crate::ink::inkj::InkjFile,
    flush: crate::crdt::PendingFlush,
    log: std::sync::Arc<crate::crdt::log::CrdtLog>,
    history: Option<(std::sync::Arc<crate::history::History>, String)>,
    svg_path: std::path::PathBuf,
    svg: SvgSnapshot,
}

impl PendingSave {
    /// Writes the new changes to the log, then the `.inkj` file and the SVG preview, each only when its
    /// content changed, and the version.
    pub fn write(self) -> Result<()> {
        self.flush.write(&self.log)?;
        let json = self.inkj.to_json();
        write_if_changed(&self.path, json.as_bytes())?;
        self.log.wrote_file(&self.path, json.as_bytes());
        if let Some((history, doc)) = &self.history {
            let _ = history.saved(doc, &json);
        }
        write_if_changed(&self.svg_path, self.svg.render().as_bytes())?;
        Ok(())
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use crate::ink::Color;

    pub(crate) fn editor() -> (tempfile::TempDir, PageEditor) {
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::Library::open(dir.path()).unwrap();
        let summary = lib.create_notebook("Test").unwrap();
        let book = lib
            .open_notebook(&crate::NotebookId::parse(&summary.id).unwrap())
            .unwrap();
        let page = book.open_page(&book.pages()[0].id).unwrap();
        (dir, PageEditor::new(page, "lined", false))
    }

    pub(crate) fn pen() -> StrokeStyle {
        StrokeStyle::for_pen(Tool::Ballpoint, Color::rgba(0, 0, 0, 255), 1.0)
    }

    pub(crate) fn horizontal(y: f64) -> Vec<InkPoint> {
        (0..=100)
            .map(|i| InkPoint::new(f64::from(i), y, i as u32 * 4).with_pressure(0.5))
            .collect()
    }

    #[test]
    fn add_undo_redo() {
        let (_dir, mut ed) = editor();
        let view = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        assert!(view.outline.len() > 8);
        assert_eq!(ed.strokes().len(), 1);
        assert!(ed.can_undo());
        let change = ed.undo();
        assert_eq!(change.removed, vec![view.id.clone()]);
        assert!(ed.strokes().is_empty());
        assert_eq!(ed.page().stroke_count(), 0);
        let change = ed.redo();
        assert_eq!(change.added.len(), 1);
        assert_eq!(change.added[0].outline, view.outline);
        assert_eq!(ed.page().stroke_count(), 1);
        assert!(!ed.can_redo());
    }

    #[test]
    fn whole_stroke_eraser() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let _b = ed.add_stroke(pen(), horizontal(50.0)).unwrap();
        let change = ed.erase_strokes_at(&[(50.0, 0.0), (50.0, 12.0)], 1.0);
        assert_eq!(change.removed, vec![a.id.clone()]);
        assert_eq!(ed.strokes().len(), 1);
        // Missing by more than the radius and half the width does nothing.
        assert!(ed.erase_strokes_at(&[(50.0, 45.0)], 4.0).is_empty());
        ed.undo();
        assert_eq!(ed.strokes().len(), 2);
    }

    #[test]
    fn precise_eraser_splits_a_stroke() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let original = ed.stroke(&a.id).unwrap().clone();
        let change = ed.erase_partial(&[(50.0, 0.0), (50.0, 20.0)], 5.0);
        assert_eq!(change.removed, vec![a.id.clone()]);
        assert_eq!(change.added.len(), 2);
        let pieces: Vec<Stroke> = change
            .added
            .iter()
            .map(|v| ed.stroke(&v.id).unwrap().clone())
            .collect();
        let (left, right) = if pieces[0].points[0].x == 0 {
            (&pieces[0], &pieces[1])
        } else {
            (&pieces[1], &pieces[0])
        };
        // Points outside the eraser are kept exactly; the cut ends lie on
        // the eraser circle (45 and 55 pt).
        assert_eq!(&left.points[..45], &original.points[..45]);
        assert_eq!(left.points.last().unwrap().x, 4500);
        assert_eq!(right.points[0].x, 5500);
        assert_eq!(&right.points[1..], &original.points[56..]);
        assert_eq!(left.extra["from"], a.id.as_str());
        assert_eq!(left.style, original.style);
        assert_eq!(left.created, original.created);
        ed.undo();
        assert_eq!(ed.strokes(), vec![a]);
    }

    #[test]
    fn precise_eraser_on_a_moved_stroke_and_single_points() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        ed.transform(
            std::slice::from_ref(&a.id),
            &[1.0, 0.0, 0.0, 1.0, 0.0, 100.0],
        );
        // The stroke now lies at y = 110: erasing at y = 10 misses it.
        assert!(ed.erase_partial(&[(50.0, 10.0)], 3.0).is_empty());
        let change = ed.erase_partial(&[(98.0, 110.0)], 5.0);
        assert_eq!(change.added.len(), 1);
        let dot = ed
            .add_stroke(pen(), vec![InkPoint::new(300.0, 300.0, 0)])
            .unwrap();
        let change = ed.erase_partial(&[(301.0, 300.0)], 2.0);
        assert_eq!(change.removed, vec![dot.id]);
        assert!(change.added.is_empty());
    }

    #[test]
    fn lasso_transform_and_delete() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let b = ed.add_stroke(pen(), horizontal(50.0)).unwrap();
        let lasso = [(-5.0, 0.0), (110.0, 0.0), (110.0, 20.0), (-5.0, 20.0)];
        assert_eq!(ed.select_lasso(&lasso), vec![a.id.clone()]);
        // Mostly inside: 60 % of the points.
        let partial = [(-5.0, 0.0), (65.0, 0.0), (65.0, 20.0), (-5.0, 20.0)];
        assert_eq!(ed.select_lasso(&partial), vec![a.id.clone()]);
        let less = [(-5.0, 0.0), (55.0, 0.0), (55.0, 20.0), (-5.0, 20.0)];
        assert!(ed.select_lasso(&less).is_empty());

        let change = ed.transform(
            std::slice::from_ref(&a.id),
            &[2.0, 0.0, 0.0, 2.0, 10.0, 0.0],
        );
        assert_eq!(change.removed, vec![a.id.clone()]);
        assert!(change.added[0].bbox[2] > 200.0);
        ed.transform(std::slice::from_ref(&a.id), &[1.0, 0.0, 0.0, 1.0, 5.0, 0.0]);
        assert_eq!(
            ed.stroke(&a.id).unwrap().transform,
            Some([2.0, 0.0, 0.0, 2.0, 15.0, 0.0])
        );
        let change = ed.delete(&[a.id.clone(), b.id.clone()]);
        assert_eq!(change.removed.len(), 2);
        assert!(ed.strokes().is_empty());
        ed.undo();
        ed.undo();
        assert_eq!(
            ed.stroke(&a.id).unwrap().transform,
            Some([2.0, 0.0, 0.0, 2.0, 10.0, 0.0])
        );
        ed.undo();
        assert_eq!(ed.stroke(&a.id).unwrap().transform, None);
        assert_eq!(ed.strokes(), vec![a, b]);
    }

    #[test]
    fn highlights_are_drawn_first() {
        let (_dir, mut ed) = editor();
        let ink = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let hl = ed
            .add_stroke(
                StrokeStyle::for_pen(Tool::Highlighter, Color::rgba(255, 225, 77, 255), 14.0),
                horizontal(10.0),
            )
            .unwrap();
        let order: Vec<StrokeId> = ed.strokes().into_iter().map(|v| v.id).collect();
        assert_eq!(order, vec![hl.id.clone(), ink.id]);
        assert!((hl.opacity - 0.35).abs() < 1e-9);
    }

    fn highlighter() -> StrokeStyle {
        StrokeStyle::for_pen(Tool::Highlighter, Color::rgba(255, 225, 77, 255), 14.0)
    }

    #[test]
    fn a_highlight_stays_under_the_ink_after_a_lasso_move() {
        // Highlighter T1: a highlight added after the ink is drawn under
        // it, also once either of them is moved with the lasso.
        let (_dir, mut ed) = editor();
        let ink = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        let hl = ed.add_stroke(highlighter(), horizontal(50.0)).unwrap();
        ed.transform(
            std::slice::from_ref(&hl.id),
            &[1.0, 0.0, 0.0, 1.0, 0.0, -40.0],
        );
        ed.transform(
            std::slice::from_ref(&ink.id),
            &[1.0, 0.0, 0.0, 1.0, 5.0, 0.0],
        );
        let later = ed.add_stroke(pen(), horizontal(12.0)).unwrap();
        let order: Vec<StrokeId> = ed.strokes().into_iter().map(|v| v.id).collect();
        assert_eq!(order, vec![hl.id.clone(), ink.id.clone(), later.id.clone()]);
        // The page's picture (SVG preview and export) draws it first too.
        let svg = ed.svg();
        let at = |id: &StrokeId| svg.find(&format!("data-id=\"{id}\"")).unwrap();
        assert!(at(&hl.id) < at(&ink.id) && at(&ink.id) < at(&later.id));
    }

    /// How often the closed polygon `flat` (x, y pairs) winds around `p`.
    fn winding(flat: &[f32], p: (f64, f64)) -> i32 {
        let pts: Vec<(f64, f64)> = flat
            .chunks_exact(2)
            .map(|c| (f64::from(c[0]), f64::from(c[1])))
            .collect();
        let mut w = 0;
        for i in 0..pts.len() {
            let (a, b) = (pts[i], pts[(i + 1) % pts.len()]);
            let side = (b.0 - a.0) * (p.1 - a.1) - (p.0 - a.0) * (b.1 - a.1);
            if a.1 <= p.1 && b.1 > p.1 && side > 0.0 {
                w += 1;
            } else if a.1 > p.1 && b.1 <= p.1 && side < 0.0 {
                w -= 1;
            }
        }
        w
    }

    #[test]
    fn a_self_crossing_highlight_is_one_fill() {
        // Highlighter T2: where a highlight crosses itself it has one color,
        // not a darker overlap and not a hole. Its outline is one path that
        // winds around the crossing (filled with the nonzero rule), and its
        // opacity is applied to that path once.
        let (_dir, mut ed) = editor();
        let path = [
            (0.0, 50.0),
            (100.0, 50.0),
            (100.0, 0.0),
            (50.0, 0.0),
            (50.0, 100.0),
        ];
        let mut points = Vec::new();
        for w in path.windows(2) {
            for k in 0..20 {
                let f = f64::from(k) / 20.0;
                let (x, y) = (
                    w[0].0 + (w[1].0 - w[0].0) * f,
                    w[0].1 + (w[1].1 - w[0].1) * f,
                );
                points.push(InkPoint::new(x, y, points.len() as u32 * 8).with_pressure(0.5));
            }
        }
        points.push(InkPoint::new(50.0, 100.0, points.len() as u32 * 8).with_pressure(0.5));
        let hl = ed.add_stroke(highlighter(), points).unwrap();
        assert_ne!(
            winding(&hl.outline, (50.0, 50.0)),
            0,
            "the crossing is filled"
        );
        assert_ne!(winding(&hl.outline, (20.0, 50.0)), 0, "the band is filled");
        assert_eq!(
            winding(&hl.outline, (75.0, 25.0)),
            0,
            "the loop's inside is not"
        );
        assert_eq!(winding(&hl.outline, (20.0, 20.0)), 0, "nor beside it");
        let svg = ed.svg();
        let paths: Vec<&str> = svg
            .lines()
            .filter(|l| l.contains(&format!("data-id=\"{}\"", hl.id)))
            .collect();
        assert_eq!(paths.len(), 1, "one path");
        assert!(!paths[0].contains("evenodd"));
        assert!(paths[0].contains("fill-opacity=\"0.35\""), "{}", paths[0]);
    }

    #[test]
    fn thousand_strokes_undo_and_redo() {
        let (_dir, mut ed) = editor();
        for i in 0..1000 {
            let pts: Vec<InkPoint> = (0..8)
                .map(|k| InkPoint::new(f64::from(k), f64::from(i % 800), k as u32))
                .collect();
            ed.add_stroke(pen(), pts).unwrap();
        }
        let before = ed.page().to_inkj().to_json();
        for _ in 0..1000 {
            ed.undo();
        }
        assert_eq!(ed.page().stroke_count(), 0);
        for _ in 0..1000 {
            ed.redo();
        }
        assert_eq!(ed.page().to_inkj().to_json(), before);
    }

    #[test]
    fn save_writes_inkj_and_svg() {
        let (_dir, mut ed) = editor();
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        ed.save().unwrap();
        let svg = std::fs::read_to_string(svg_path(&ed.page().path())).unwrap();
        assert!(svg.starts_with("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"595.28pt\""));
        assert!(svg.contains(&format!("data-id=\"{}\"", a.id)));
        assert!(svg.contains("M0 60.38H595.28"));
        assert!(
            std::fs::read_to_string(ed.page().path())
                .unwrap()
                .contains(a.id.as_str())
        );
    }

    #[test]
    fn locked_pages_refuse_edits() {
        let (_dir, mut ed) = editor();
        ed.set_locked(true);
        assert!(ed.add_stroke(pen(), horizontal(10.0)).is_err());
        ed.set_locked(false);
        let a = ed.add_stroke(pen(), horizontal(10.0)).unwrap();
        ed.set_locked(true);
        assert!(ed.delete(&[a.id]).is_empty());
    }
}
