// SPDX-License-Identifier: GPL-3.0-or-later

//! Notebooks, pages, strokes and the pen box (M1), the same API as the
//! UniFFI bindings. Numbers are JS numbers (f64); the core rounds them to
//! the ink format's units.

use std::sync::{Arc, Mutex, MutexGuard};

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::{Error, Result};

use crate::to_js_error;

pub(crate) fn invalid(detail: impl ToString) -> Error {
    Error::from_reason(detail.to_string())
}

pub(crate) fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

#[napi(string_enum = "lowercase")]
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum PenTool {
    Ballpoint,
    Fountain,
    Pencil,
    Highlighter,
    /// Flat nib at an angle (M4).
    Calligraphy,
    /// Soft marker with feathered edges (M4).
    SoftPaint,
    /// Pressure and speed brush (M4).
    Brush,
    /// Masking tape (M4).
    Tape,
    /// Watercolor brush (PEN-34, M12).
    Watercolor,
}

impl From<&core::Tool> for PenTool {
    fn from(tool: &core::Tool) -> Self {
        match tool {
            core::Tool::Fountain => PenTool::Fountain,
            core::Tool::Pencil => PenTool::Pencil,
            core::Tool::Highlighter => PenTool::Highlighter,
            core::Tool::Calligraphy => PenTool::Calligraphy,
            core::Tool::SoftPaint => PenTool::SoftPaint,
            core::Tool::Brush => PenTool::Brush,
            core::Tool::Tape => PenTool::Tape,
            core::Tool::Watercolor => PenTool::Watercolor,
            _ => PenTool::Ballpoint,
        }
    }
}

impl From<PenTool> for core::Tool {
    fn from(tool: PenTool) -> Self {
        match tool {
            PenTool::Ballpoint => core::Tool::Ballpoint,
            PenTool::Fountain => core::Tool::Fountain,
            PenTool::Pencil => core::Tool::Pencil,
            PenTool::Highlighter => core::Tool::Highlighter,
            PenTool::Calligraphy => core::Tool::Calligraphy,
            PenTool::SoftPaint => core::Tool::SoftPaint,
            PenTool::Brush => core::Tool::Brush,
            PenTool::Tape => core::Tool::Tape,
            PenTool::Watercolor => core::Tool::Watercolor,
        }
    }
}

/// One pen sample: `x`, `y` in pt; `pressure` 0..1 (negative or NaN:
/// unknown); `altitude` and `azimuth` in radians (NaN: unknown; a negative
/// altitude is unknown too); `tMs` since the stroke started.
#[napi(object)]
pub struct InkPoint {
    pub x: f64,
    pub y: f64,
    pub pressure: f64,
    pub altitude: f64,
    pub azimuth: f64,
    pub t_ms: u32,
}

impl InkPoint {
    /// A core sample in the units the app measures in.
    #[cfg_attr(test, allow(dead_code))]
    pub(crate) fn from_core(p: &core::InkPoint) -> Self {
        InkPoint {
            x: p.x_pt(),
            y: p.y_pt(),
            pressure: p.pressure_fraction().unwrap_or(-1.0),
            altitude: p.altitude_degrees().map_or(-1.0, f64::to_radians),
            azimuth: p.azimuth_degrees().map_or(f64::NAN, f64::to_radians),
            t_ms: u32::try_from(p.t.max(0)).unwrap_or(0),
        }
    }

    pub(crate) fn to_core(&self) -> Option<core::InkPoint> {
        if !(self.x.is_finite() && self.y.is_finite()) {
            return None;
        }
        let mut p = core::InkPoint::new(self.x, self.y, self.t_ms);
        if self.pressure.is_finite() && self.pressure >= 0.0 {
            p = p.with_pressure(self.pressure);
        }
        if self.altitude.is_finite() && self.altitude >= 0.0 {
            p = p.with_altitude(self.altitude.to_degrees());
        }
        if self.azimuth.is_finite() {
            p = p.with_azimuth(self.azimuth.to_degrees());
        }
        Some(p)
    }
}

pub(crate) fn core_points(points: &[InkPoint]) -> Vec<core::InkPoint> {
    points.iter().filter_map(InkPoint::to_core).collect()
}

pub(crate) fn path_points(points: &[InkPoint]) -> Vec<(f64, f64)> {
    points
        .iter()
        .filter(|p| p.x.is_finite() && p.y.is_finite())
        .map(|p| (p.x, p.y))
        .collect()
}

#[napi(object)]
pub struct StrokeStyle {
    pub tool: PenTool,
    /// `#RRGGBBAA` (`#RRGGBB` is accepted).
    pub color: String,
    /// Base width in pt.
    pub width: f64,
}

impl StrokeStyle {
    pub(crate) fn to_core(&self) -> Result<core::StrokeStyle> {
        let color = core::Color::parse(&self.color).map_err(invalid)?;
        if !(self.width.is_finite() && self.width > 0.0) {
            return Err(invalid("stroke width must be positive"));
        }
        let tool = match self.tool {
            PenTool::Ballpoint => core::Tool::Ballpoint,
            PenTool::Fountain => core::Tool::Fountain,
            PenTool::Pencil => core::Tool::Pencil,
            PenTool::Highlighter => core::Tool::Highlighter,
            PenTool::Calligraphy => core::Tool::Calligraphy,
            PenTool::SoftPaint => core::Tool::SoftPaint,
            PenTool::Brush => core::Tool::Brush,
            PenTool::Tape => core::Tool::Tape,
            PenTool::Watercolor => core::Tool::Watercolor,
        };
        Ok(core::StrokeStyle::for_pen(tool, color, self.width))
    }
}

impl From<&core::StrokeStyle> for StrokeStyle {
    fn from(s: &core::StrokeStyle) -> Self {
        StrokeStyle {
            tool: (&s.tool).into(),
            color: s.color.as_str().to_owned(),
            width: s.width,
        }
    }
}

#[napi(object)]
pub struct Rect {
    pub x: f64,
    pub y: f64,
    pub width: f64,
    pub height: f64,
}

#[napi(object)]
pub struct StrokeView {
    pub id: String,
    pub style: StrokeStyle,
    pub bbox: Rect,
    /// Closed polygon `x0, y0, x1, y1, ...` in pt; fill with the nonzero
    /// rule.
    pub outline: Vec<f64>,
    pub opacity: f64,
    /// The layer id (M4).
    pub layer: String,
    /// Fractional order key within the layer (M4).
    pub z: String,
    /// The shape kind when the stroke is a shape.
    pub shape: Option<String>,
    /// Fill polygon of a filled shape, drawn under `outline`.
    pub fill_outline: Vec<f64>,
    pub fill_color: Option<String>,
    /// Tape pattern.
    pub pattern: Option<String>,
    pub mirror_of: Option<String>,
    pub group: Option<String>,
}

impl From<core::StrokeView> for StrokeView {
    fn from(v: core::StrokeView) -> Self {
        let [x0, y0, x1, y1] = v.bbox;
        StrokeView {
            id: v.id.to_string(),
            style: (&v.style).into(),
            bbox: Rect {
                x: x0,
                y: y0,
                width: x1 - x0,
                height: y1 - y0,
            },
            outline: v.outline.into_iter().map(f64::from).collect(),
            opacity: v.opacity,
            layer: v.layer.to_string(),
            z: v.z,
            shape: v.shape,
            fill_outline: v.fill_outline.into_iter().map(f64::from).collect(),
            fill_color: v.fill_color,
            pattern: v.pattern,
            mirror_of: v.mirror_of,
            group: v.group,
        }
    }
}

#[napi(object)]
pub struct PageChange {
    pub added: Vec<StrokeView>,
    pub removed: Vec<String>,
    /// Objects to (re)draw (M4).
    pub added_objects: Vec<crate::canvas::CanvasObject>,
    pub removed_objects: Vec<String>,
}

impl From<core::PageChange> for PageChange {
    fn from(c: core::PageChange) -> Self {
        PageChange {
            added: c.added.into_iter().map(Into::into).collect(),
            removed: c.removed.into_iter().map(|id| id.to_string()).collect(),
            added_objects: c.added_objects.into_iter().map(Into::into).collect(),
            removed_objects: c.removed_objects,
        }
    }
}

#[napi(object)]
pub struct Affine {
    pub a: f64,
    pub b: f64,
    pub c: f64,
    pub d: f64,
    pub tx: f64,
    pub ty: f64,
}

#[napi(object)]
pub struct PageSummary {
    pub id: String,
    pub index: u32,
    pub template: String,
    pub width: f64,
    pub height: f64,
    pub bookmarked: bool,
    pub modified_ms: i64,
    /// `paper` or `whiteboard` (M4).
    pub kind: String,
    pub locked: bool,
    pub planner_date: Option<String>,
    /// How the page is shown, clockwise: 0, 90, 180 or 270 (M12, PAG-28).
    pub rotation: u32,
}

/// How a turned page is shown (PAG-28): the outline as shown, and the
/// transforms from the page to the view and back.
#[napi(object)]
pub struct PageTurn {
    pub rotation: u32,
    pub width: f64,
    pub height: f64,
    pub to_view: Affine,
    pub to_page: Affine,
}

fn affine_of(m: &[f64; 6]) -> Affine {
    Affine {
        a: m[0],
        b: m[1],
        c: m[2],
        d: m[3],
        tx: m[4],
        ty: m[5],
    }
}

/// How a page of `width` × `height` pt is shown at `rotation` (PAG-28).
#[napi]
pub fn page_turn(rotation: u32, width: f64, height: f64) -> PageTurn {
    let t = core::turn::PageTurn::new(rotation, width, height);
    PageTurn {
        rotation: t.rotation,
        width: t.width,
        height: t.height,
        to_view: affine_of(&t.to_view),
        to_page: affine_of(&t.to_page),
    }
}

/// A page in the notebook's Deleted pages (PAG-08).
#[napi(object)]
pub struct DeletedPage {
    /// The page; its `index` is where it comes back when restored now.
    pub page: PageSummary,
    pub deleted_ms: i64,
    /// Whole days until it is removed for good; 0 when due.
    pub days_left: u32,
}

impl From<core::DeletedPage> for DeletedPage {
    fn from(p: core::DeletedPage) -> Self {
        DeletedPage {
            page: p.page.into(),
            deleted_ms: p.deleted_ms,
            days_left: p.days_left,
        }
    }
}

impl From<core::PageSummary> for PageSummary {
    fn from(p: core::PageSummary) -> Self {
        PageSummary {
            id: p.id.to_string(),
            index: p.index,
            template: p.template,
            width: p.width,
            height: p.height,
            bookmarked: p.bookmarked,
            modified_ms: p.modified_ms,
            kind: p.kind,
            locked: p.locked,
            planner_date: p.planner_date,
            rotation: p.rotation,
        }
    }
}

#[napi(object)]
pub struct PenPreset {
    pub id: String,
    pub name: String,
    pub style: StrokeStyle,
}

impl From<core::PenPreset> for PenPreset {
    fn from(p: core::PenPreset) -> Self {
        PenPreset {
            id: p.id,
            name: p.name,
            style: (&p.style).into(),
        }
    }
}

impl PenPreset {
    pub(crate) fn into_core(self) -> Result<core::PenPreset> {
        Ok(core::PenPreset {
            style: self.style.to_core()?,
            id: self.id,
            name: self.name,
        })
    }
}

/// Outline of the stroke being drawn, from the points so far.
#[napi]
pub fn stroke_outline(style: StrokeStyle, points: Vec<InkPoint>) -> Vec<f64> {
    let Ok(style) = style.to_core() else {
        return Vec::new();
    };
    core::ink::geometry::outline(&style, &core_points(&points), None)
        .into_iter()
        .map(f64::from)
        .collect()
}

/// What one touch event adds to the wet ink (#190, #182): `piece` is final
/// and kept until the pen lifts (empty when there is none), `live` replaces
/// the previous live polygon, `restart` drops the pieces kept so far.
/// Polygons are `x0, y0, x1, y1, ...` in pt.
#[napi(object)]
pub struct WetInk {
    pub restart: bool,
    pub piece: Vec<f64>,
    pub live: Vec<f64>,
}

/// The stroke the pen is drawing, as wet ink: each event costs the same
/// however long the stroke is. The pieces and the live polygon overlap a
/// little, so fill them in one opaque color and apply the stroke's opacity
/// to them as a group.
#[napi]
pub struct WetStroke {
    /// `None` for an invalid style: it draws nothing.
    inner: Option<core::ink::wet::WetOutline>,
}

#[napi]
impl WetStroke {
    #[napi(constructor)]
    pub fn new(style: StrokeStyle) -> Self {
        WetStroke {
            inner: style
                .to_core()
                .ok()
                .map(|style| core::ink::wet::WetOutline::new(&style)),
        }
    }

    /// Adds the points the pen gave since the last call; `predicted` points
    /// are drawn this once and not kept.
    #[napi]
    pub fn add(&mut self, points: Vec<InkPoint>, predicted: Vec<InkPoint>) -> WetInk {
        let Some(wet) = self.inner.as_mut() else {
            return WetInk {
                restart: false,
                piece: Vec::new(),
                live: Vec::new(),
            };
        };
        let update = wet.add(&core_points(&points), &core_points(&predicted));
        let flat =
            |polygon: Vec<(f64, f64)>| polygon.into_iter().flat_map(|(x, y)| [x, y]).collect();
        WetInk {
            restart: update.restart,
            piece: flat(update.piece),
            live: flat(update.live),
        }
    }
}

#[napi]
pub fn builtin_templates() -> Vec<String> {
    core::builtin_templates()
}

pub(crate) fn page_id(id: &str) -> Result<core::PageId> {
    core::PageId::parse(id).map_err(invalid)
}

#[napi]
pub struct InkNotebook {
    pub(crate) inner: Arc<Mutex<core::Notebook>>,
}

impl InkNotebook {
    pub(crate) fn new(notebook: Arc<Mutex<core::Notebook>>) -> Self {
        InkNotebook { inner: notebook }
    }
}

#[napi]
impl InkNotebook {
    #[napi]
    pub fn id(&self) -> String {
        lock(&self.inner).id().to_string()
    }

    #[napi]
    pub fn title(&self) -> String {
        lock(&self.inner).title()
    }

    #[napi]
    pub fn pages(&self) -> Vec<PageSummary> {
        lock(&self.inner)
            .page_summaries()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    pub fn add_page(&self, at: u32, template: String) -> Result<PageSummary> {
        lock(&self.inner)
            .insert_page(at as usize, &template)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn move_page(&self, from: u32, to: u32) -> Result<()> {
        lock(&self.inner)
            .move_page(from as usize, to as usize)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn duplicate_page(&self, page_id: String) -> Result<PageSummary> {
        let id = self::page_id(&page_id)?;
        lock(&self.inner)
            .duplicate_page(&id)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn delete_page(&self, page_id: String) -> Result<()> {
        let id = self::page_id(&page_id)?;
        lock(&self.inner).delete_page(&id).map_err(to_js_error)
    }

    /// The pages in Deleted pages, the most recently deleted first.
    #[napi]
    pub fn deleted_pages(&self) -> Vec<DeletedPage> {
        lock(&self.inner)
            .deleted_pages()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Puts a deleted page back in its old place and returns it.
    #[napi]
    pub fn restore_page(&self, page_id: String) -> Result<PageSummary> {
        let id = self::page_id(&page_id)?;
        lock(&self.inner)
            .restore_page(&id)
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn set_template(&self, page_id: String, template: String) -> Result<()> {
        let id = self::page_id(&page_id)?;
        lock(&self.inner)
            .set_template(&id, &template)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn set_bookmark(&self, page_id: String, bookmarked: bool) -> Result<()> {
        let id = self::page_id(&page_id)?;
        lock(&self.inner)
            .set_bookmark(&id, bookmarked)
            .map_err(to_js_error)
    }

    /// Turns pages `quarters` quarter turns clockwise, or counterclockwise
    /// when negative (PAG-28); returns the turned pages.
    #[napi]
    pub fn rotate_pages(&self, page_ids: Vec<String>, quarters: i32) -> Result<Vec<PageSummary>> {
        let ids = page_ids
            .iter()
            .map(|p| self::page_id(p))
            .collect::<Result<Vec<_>>>()?;
        Ok(lock(&self.inner)
            .rotate_pages(&ids, quarters)
            .map_err(to_js_error)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    pub fn open_page(&self, page_id: String) -> Result<InkPage> {
        let id = self::page_id(&page_id)?;
        let editor = lock(&self.inner).open_editor(&id).map_err(to_js_error)?;
        Ok(InkPage {
            id,
            notebook: Some(Arc::clone(&self.inner)),
            editor,
        })
    }

    #[napi]
    pub fn page_svg(&self, page_id: String) -> Result<String> {
        let id = self::page_id(&page_id)?;
        lock(&self.inner).page_svg(&id).map_err(to_js_error)
    }
}

#[napi]
pub struct InkPage {
    pub(crate) id: core::PageId,
    /// `None` for a handwriting block in a note (M4), which has no notebook.
    pub(crate) notebook: Option<Arc<Mutex<core::Notebook>>>,
    pub(crate) editor: Arc<Mutex<core::PageEditor>>,
}

impl InkPage {
    /// A page of a PDF's ink notebook (M3).
    pub(crate) fn for_document(
        id: core::PageId,
        notebook: Arc<Mutex<core::Notebook>>,
    ) -> Result<Self> {
        let editor = lock(&notebook).open_editor(&id).map_err(to_js_error)?;
        Ok(InkPage {
            id,
            notebook: Some(notebook),
            editor,
        })
    }
}

pub(crate) fn stroke_ids(ids: &[String]) -> Vec<core::StrokeId> {
    ids.iter()
        .filter_map(|id| core::StrokeId::parse(id).ok())
        .collect()
}

#[napi]
impl InkPage {
    pub(crate) fn editor(&self) -> MutexGuard<'_, core::PageEditor> {
        lock(&self.editor)
    }

    #[napi]
    pub fn summary(&self) -> Result<PageSummary> {
        match &self.notebook {
            Some(book) => lock(book)
                .page_summary(&self.id)
                .map(Into::into)
                .map_err(to_js_error),
            None => Ok(core::inkblock::block_summary(&self.editor()).into()),
        }
    }

    #[napi]
    pub fn strokes(&self) -> Vec<StrokeView> {
        self.editor()
            .strokes()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    pub fn add_stroke(&self, style: StrokeStyle, points: Vec<InkPoint>) -> Result<StrokeView> {
        let style = style.to_core()?;
        self.editor()
            .add_stroke(style, core_points(&points))
            .map(Into::into)
            .map_err(to_js_error)
    }

    #[napi]
    pub fn erase_strokes_at(&self, path: Vec<InkPoint>, radius: f64) -> PageChange {
        self.editor()
            .erase_strokes_at(&path_points(&path), radius)
            .into()
    }

    #[napi]
    pub fn erase_partial(&self, path: Vec<InkPoint>, radius: f64) -> PageChange {
        self.editor()
            .erase_partial(&path_points(&path), radius)
            .into()
    }

    #[napi]
    pub fn select_lasso(&self, polygon: Vec<f64>) -> Vec<String> {
        let polygon: Vec<(f64, f64)> = polygon.chunks_exact(2).map(|p| (p[0], p[1])).collect();
        self.editor()
            .select_lasso(&polygon)
            .into_iter()
            .map(|id| id.to_string())
            .collect()
    }

    #[napi]
    pub fn transform(&self, ids: Vec<String>, m: Affine) -> PageChange {
        let m = [m.a, m.b, m.c, m.d, m.tx, m.ty];
        self.editor().transform(&stroke_ids(&ids), &m).into()
    }

    /// Deletes strokes and (M4) objects by id. Locked objects stay. One
    /// undo step.
    #[napi]
    pub fn delete(&self, ids: Vec<String>) -> PageChange {
        let sel = core::edit::Selection {
            strokes: stroke_ids(&ids),
            objects: ids,
            locked_skipped: 0,
        };
        self.editor().delete_items(&sel).into()
    }

    #[napi]
    pub fn undo(&self) -> PageChange {
        let linked = match &self.notebook {
            Some(book) => lock(book).undo_page(&self.id),
            None => Err(core::Error::NotFound("notebook".into())),
        };
        match linked {
            Ok(change) => change.into(),
            Err(_) => self.editor().undo().into(),
        }
    }

    #[napi]
    pub fn redo(&self) -> PageChange {
        let linked = match &self.notebook {
            Some(book) => lock(book).redo_page(&self.id),
            None => Err(core::Error::NotFound("notebook".into())),
        };
        match linked {
            Ok(change) => change.into(),
            Err(_) => self.editor().redo().into(),
        }
    }

    #[napi]
    pub fn can_undo(&self) -> bool {
        self.editor().can_undo()
    }

    #[napi]
    pub fn can_redo(&self) -> bool {
        self.editor().can_redo()
    }

    #[napi]
    pub fn save(&self) -> Result<()> {
        self.editor().save().map_err(to_js_error)
    }

    /// Applies the changes other devices made to this page since the last
    /// call and returns what to redraw.
    #[napi]
    pub fn take_remote_change(&self) -> PageChange {
        self.editor()
            .take_remote_change()
            .unwrap_or_default()
            .into()
    }
}
