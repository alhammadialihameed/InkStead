// SPDX-License-Identifier: GPL-3.0-or-later

//! Notebooks, pages, strokes and the pen box (M1).

use std::sync::{Arc, Mutex, MutexGuard};

use inkstead_core as core;

use crate::InksteadError;

pub(crate) fn invalid(detail: impl ToString) -> InksteadError {
    InksteadError::InvalidArgument {
        detail: detail.to_string(),
    }
}

pub(crate) fn lock<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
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
    /// Pen types this version does not know are drawn as a ballpoint
    /// (PEN-07).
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

/// One pen sample as the platform measures it.
///
/// - `x`, `y`: page coordinates in pt, origin top left, y down.
/// - `pressure`: 0 to 1; negative or NaN when the pen has no pressure.
/// - `altitude`: radians, 0 = flat, pi/2 = upright; negative or NaN when
///   unknown.
/// - `azimuth`: radians, clockwise from the page's +x axis as seen on
///   screen; NaN when unknown.
/// - `t_ms`: milliseconds since the stroke's first sample.
///
/// The core rounds every value to the units of the ink format (1/100 pt,
/// 1/1000 pressure, 1/100 degree), so the outline of the live stroke is the
/// outline of the stored one.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct InkPoint {
    pub x: f32,
    pub y: f32,
    pub pressure: f32,
    pub altitude: f32,
    pub azimuth: f32,
    pub t_ms: u32,
}

impl InkPoint {
    pub(crate) fn to_core(self) -> Option<core::InkPoint> {
        if !(self.x.is_finite() && self.y.is_finite()) {
            return None;
        }
        let mut p = core::InkPoint::new(f64::from(self.x), f64::from(self.y), self.t_ms);
        if self.pressure.is_finite() && self.pressure >= 0.0 {
            p = p.with_pressure(f64::from(self.pressure));
        }
        if self.altitude.is_finite() && self.altitude >= 0.0 {
            p = p.with_altitude(f64::from(self.altitude).to_degrees());
        }
        if self.azimuth.is_finite() {
            p = p.with_azimuth(f64::from(self.azimuth).to_degrees());
        }
        Some(p)
    }

    /// A core sample in the units the platforms measure in.
    pub(crate) fn from_core(p: &core::InkPoint) -> Self {
        InkPoint {
            x: p.x_pt() as f32,
            y: p.y_pt() as f32,
            pressure: p.pressure_fraction().map_or(-1.0, |v| v as f32),
            altitude: p.altitude_degrees().map_or(-1.0, |v| v.to_radians() as f32),
            azimuth: p
                .azimuth_degrees()
                .map_or(f32::NAN, |v| v.to_radians() as f32),
            t_ms: u32::try_from(p.t.max(0)).unwrap_or(0),
        }
    }

    fn xy(self) -> Option<(f64, f64)> {
        (self.x.is_finite() && self.y.is_finite()).then(|| (f64::from(self.x), f64::from(self.y)))
    }
}

pub(crate) fn core_points(points: Vec<InkPoint>) -> Vec<core::InkPoint> {
    points.into_iter().filter_map(InkPoint::to_core).collect()
}

pub(crate) fn path_points(points: Vec<InkPoint>) -> Vec<(f64, f64)> {
    points.into_iter().filter_map(InkPoint::xy).collect()
}

/// Pen, color (`#RRGGBBAA`, `#RRGGBB` is accepted) and base width in pt.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct StrokeStyle {
    pub tool: PenTool,
    pub color: String,
    pub width: f32,
}

impl StrokeStyle {
    pub(crate) fn to_core(&self) -> Result<core::StrokeStyle, InksteadError> {
        let color = core::Color::parse(&self.color).map_err(invalid)?;
        if !(self.width.is_finite() && self.width > 0.0) {
            return Err(invalid("stroke width must be positive"));
        }
        Ok(core::StrokeStyle::for_pen(
            self.tool.into(),
            color,
            f64::from(self.width),
        ))
    }
}

impl From<&core::StrokeStyle> for StrokeStyle {
    fn from(s: &core::StrokeStyle) -> Self {
        StrokeStyle {
            tool: (&s.tool).into(),
            color: s.color.as_str().to_owned(),
            width: s.width as f32,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct Rect {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

/// A stroke ready to draw: fill `outline` (a closed polygon, page
/// coordinates in pt) with the nonzero rule in `style.color`, at `opacity`
/// on top of the color's alpha. Strokes come in draw order.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct StrokeView {
    pub id: String,
    pub style: StrokeStyle,
    /// The box around the outline.
    pub bbox: Rect,
    pub outline: Vec<f32>,
    pub opacity: f32,
    /// The layer id (M4).
    pub layer: String,
    /// Fractional order key within the layer (M4).
    pub z: String,
    /// The shape kind when the stroke is a shape (`rect`, `ellipse`, ...).
    pub shape: Option<String>,
    /// Fill polygon of a filled shape, drawn under `outline` in
    /// `fill_color`; empty when there is no fill.
    pub fill_outline: Vec<f32>,
    pub fill_color: Option<String>,
    /// Tape pattern: `solid`, `stripes`, `dots`, `checks` or `washi`.
    pub pattern: Option<String>,
    /// The stroke this one mirrors (PEN-29).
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
                x: x0 as f32,
                y: y0 as f32,
                width: (x1 - x0) as f32,
                height: (y1 - y0) as f32,
            },
            outline: v.outline,
            opacity: v.opacity as f32,
            layer: v.layer.to_string(),
            z: v.z,
            shape: v.shape,
            fill_outline: v.fill_outline,
            fill_color: v.fill_color,
            pattern: v.pattern,
            mirror_of: v.mirror_of,
            group: v.group,
        }
    }
}

/// What to redraw after an edit, undo or redo: remove `removed` first, then
/// draw `added`. A stroke that changed (moved, scaled) is in both.
#[derive(Clone, Debug, Default, PartialEq, uniffi::Record)]
pub struct PageChange {
    pub added: Vec<StrokeView>,
    pub removed: Vec<String>,
    /// Objects to (re)draw (M4). An object that changed is in both lists.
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

/// Affine transform: `x' = a*x + c*y + tx`, `y' = b*x + d*y + ty`.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct Affine {
    pub a: f32,
    pub b: f32,
    pub c: f32,
    pub d: f32,
    pub tx: f32,
    pub ty: f32,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct PageSummary {
    pub id: String,
    /// Position in the notebook, from 0.
    pub index: u32,
    /// `blank`, `lined`, `dotted` or `grid`.
    pub template: String,
    /// Paper size in pt.
    pub width: f32,
    pub height: f32,
    pub bookmarked: bool,
    /// Last saved change of the page, Unix milliseconds.
    pub modified_ms: i64,
    /// `paper` or `whiteboard` (M4).
    pub kind: String,
    /// Locked against editing (M4).
    pub locked: bool,
    /// The period of a planner page: `2027`, `2027-03`, `2027-W11` or
    /// `2027-03-15` (M4).
    pub planner_date: Option<String>,
    /// How the page is shown, clockwise: 0, 90, 180 or 270 (M12, PAG-28).
    /// `width` and `height` stay the page's own size; [`page_turn`] gives
    /// the outline as shown and the transforms.
    #[uniffi(default = 0)]
    pub rotation: u32,
}

/// A page in the notebook's Deleted pages (PAG-08).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct DeletedPage {
    /// The page; its `index` is where it comes back when restored now.
    pub page: PageSummary,
    /// When it was deleted, Unix milliseconds.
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
            width: p.width as f32,
            height: p.height as f32,
            bookmarked: p.bookmarked,
            modified_ms: p.modified_ms,
            kind: p.kind,
            locked: p.locked,
            planner_date: p.planner_date,
            rotation: p.rotation,
        }
    }
}

/// How a turned page is shown (PAG-28): the outline as shown, and the
/// transforms from the page to the view and back. Draw the page through
/// `to_view`; send every touch through `to_page` before the core sees it.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct PageTurn {
    pub rotation: u32,
    pub width: f32,
    pub height: f32,
    pub to_view: Affine,
    pub to_page: Affine,
}

fn affine_of(m: &[f64; 6]) -> Affine {
    Affine {
        a: m[0] as f32,
        b: m[1] as f32,
        c: m[2] as f32,
        d: m[3] as f32,
        tx: m[4] as f32,
        ty: m[5] as f32,
    }
}

/// How a page of `width` × `height` pt is shown at `rotation` (PAG-28).
#[uniffi::export]
pub fn page_turn(rotation: u32, width: f32, height: f32) -> PageTurn {
    let t = core::turn::PageTurn::new(rotation, f64::from(width), f64::from(height));
    PageTurn {
        rotation: t.rotation,
        width: t.width as f32,
        height: t.height as f32,
        to_view: affine_of(&t.to_view),
        to_page: affine_of(&t.to_page),
    }
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct PenPreset {
    /// Empty for a new preset; the core assigns an id when saving.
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
    pub(crate) fn into_core(self) -> Result<core::PenPreset, InksteadError> {
        Ok(core::PenPreset {
            style: self.style.to_core()?,
            id: self.id,
            name: self.name,
        })
    }
}

/// The outline of a stroke that is still being drawn, from the points so
/// far. Same polygon format as `StrokeView.outline`; empty for an invalid
/// style or no points.
#[uniffi::export]
pub fn stroke_outline(style: StrokeStyle, points: Vec<InkPoint>) -> Vec<f32> {
    let Ok(style) = style.to_core() else {
        return Vec::new();
    };
    core::ink::geometry::outline(&style, &core_points(points), None)
}

/// What changed in the wet ink since the last event. Polygons in the format
/// of `stroke_outline`, filled with the nonzero rule.
#[derive(Clone, Debug, Default, PartialEq, uniffi::Record)]
pub struct WetInk {
    /// Drop the pieces received so far; the settled part changed. Rare.
    pub restart: bool,
    /// A new piece that is final, or empty. Keep it until the pen lifts.
    pub piece: Vec<f32>,
    /// The rest of the stroke, replacing the previous live polygon.
    pub live: Vec<f32>,
}

/// The stroke the pen is drawing, as wet ink (#190): each event costs the
/// same however long the stroke is. Together, the pieces and the live
/// polygon cover exactly what `stroke_outline` of all points so far covers.
/// They overlap a little, so fill them in one opaque color and apply the
/// stroke's opacity to them as a group.
#[derive(uniffi::Object)]
pub struct WetStroke {
    /// `None` for an invalid style: it draws nothing.
    inner: Mutex<Option<core::ink::wet::WetOutline>>,
}

#[uniffi::export]
impl WetStroke {
    #[uniffi::constructor]
    pub fn new(style: StrokeStyle) -> Arc<Self> {
        let wet = style
            .to_core()
            .ok()
            .map(|style| core::ink::wet::WetOutline::new(&style));
        Arc::new(WetStroke {
            inner: Mutex::new(wet),
        })
    }

    /// Adds the points the pen gave since the last call; `predicted` points
    /// are drawn this once and not kept.
    pub fn add(&self, points: Vec<InkPoint>, predicted: Vec<InkPoint>) -> WetInk {
        let mut wet = lock(&self.inner);
        let Some(wet) = wet.as_mut() else {
            return WetInk::default();
        };
        let update = wet.add(&core_points(points), &core_points(predicted));
        let flat = |polygon: Vec<(f64, f64)>| {
            polygon
                .into_iter()
                .flat_map(|(x, y)| [x as f32, y as f32])
                .collect()
        };
        WetInk {
            restart: update.restart,
            piece: flat(update.piece),
            live: flat(update.live),
        }
    }
}

/// The built-in paper templates: `blank`, `lined`, `dotted`, `grid`.
#[uniffi::export]
pub fn builtin_templates() -> Vec<String> {
    core::builtin_templates()
}

pub(crate) fn page_id(id: &str) -> Result<core::PageId, InksteadError> {
    core::PageId::parse(id).map_err(invalid)
}

/// An open notebook. Safe to use from any thread.
#[derive(uniffi::Object)]
pub struct InkNotebook {
    pub(crate) inner: Arc<Mutex<core::Notebook>>,
}

impl InkNotebook {
    pub(crate) fn new(notebook: Arc<Mutex<core::Notebook>>) -> Arc<Self> {
        Arc::new(InkNotebook { inner: notebook })
    }
}

#[uniffi::export]
impl InkNotebook {
    pub fn id(&self) -> String {
        lock(&self.inner).id().to_string()
    }

    pub fn title(&self) -> String {
        lock(&self.inner).title()
    }

    /// The pages in order.
    pub fn pages(&self) -> Vec<PageSummary> {
        lock(&self.inner)
            .page_summaries()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Inserts a page at position `at` (past the end appends).
    pub fn add_page(&self, at: u32, template: String) -> Result<PageSummary, InksteadError> {
        Ok(lock(&self.inner)
            .insert_page(at as usize, &template)?
            .into())
    }

    /// Moves the page at position `from` to position `to`.
    pub fn move_page(&self, from: u32, to: u32) -> Result<(), InksteadError> {
        Ok(lock(&self.inner).move_page(from as usize, to as usize)?)
    }

    /// Copies a page to a new page right after it.
    pub fn duplicate_page(&self, page_id: String) -> Result<PageSummary, InksteadError> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).duplicate_page(&id)?.into())
    }

    /// Moves a page to the notebook's deleted pages. The last page is
    /// replaced by an empty one.
    pub fn delete_page(&self, page_id: String) -> Result<(), InksteadError> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).delete_page(&id)?)
    }

    /// The pages in Deleted pages, the most recently deleted first. They
    /// are kept 30 days.
    pub fn deleted_pages(&self) -> Vec<DeletedPage> {
        lock(&self.inner)
            .deleted_pages()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Puts a deleted page back in its old place and returns it.
    pub fn restore_page(&self, page_id: String) -> Result<PageSummary, InksteadError> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).restore_page(&id)?.into())
    }

    pub fn set_template(&self, page_id: String, template: String) -> Result<(), InksteadError> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).set_template(&id, &template)?)
    }

    pub fn set_bookmark(&self, page_id: String, bookmarked: bool) -> Result<(), InksteadError> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).set_bookmark(&id, bookmarked)?)
    }

    /// Turns pages `quarters` quarter turns clockwise, or counterclockwise
    /// when negative (PAG-28); returns the turned pages. Turning back
    /// undoes it. Whiteboards don't turn.
    pub fn rotate_pages(
        &self,
        page_ids: Vec<String>,
        quarters: i32,
    ) -> Result<Vec<PageSummary>, InksteadError> {
        let ids = page_ids
            .iter()
            .map(|p| self::page_id(p))
            .collect::<Result<Vec<_>, _>>()?;
        Ok(lock(&self.inner)
            .rotate_pages(&ids, quarters)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    /// Opens a page for drawing. Opening the same page again returns an
    /// object for the same page state.
    pub fn open_page(&self, page_id: String) -> Result<Arc<InkPage>, InksteadError> {
        let id = self::page_id(&page_id)?;
        let editor = lock(&self.inner).open_editor(&id)?;
        Ok(Arc::new(InkPage {
            id,
            notebook: Some(Arc::clone(&self.inner)),
            editor,
        }))
    }

    /// The saved SVG preview of a page, for thumbnails.
    pub fn page_svg(&self, page_id: String) -> Result<String, InksteadError> {
        let id = self::page_id(&page_id)?;
        Ok(lock(&self.inner).page_svg(&id)?)
    }
}

/// Page saves one at a time, from the copy to the written files (see [`InkPage::save`]).
pub(crate) static PAGE_SAVES: Mutex<()> = Mutex::new(());

/// An open page. Safe to use from any thread; calls are serialized.
#[derive(uniffi::Object)]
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
    ) -> Result<Arc<Self>, InksteadError> {
        let editor = lock(&notebook).open_editor(&id)?;
        Ok(Arc::new(InkPage {
            id,
            notebook: Some(notebook),
            editor,
        }))
    }

    pub(crate) fn editor(&self) -> MutexGuard<'_, core::PageEditor> {
        lock(&self.editor)
    }
}

pub(crate) fn stroke_ids(ids: Vec<String>) -> Vec<core::StrokeId> {
    ids.iter()
        .filter_map(|id| core::StrokeId::parse(id).ok())
        .collect()
}

#[uniffi::export]
impl InkPage {
    pub fn summary(&self) -> Result<PageSummary, InksteadError> {
        let summary = match &self.notebook {
            Some(book) => lock(book).page_summary(&self.id)?,
            None => core::inkblock::block_summary(&self.editor()),
        };
        Ok(summary.into())
    }

    /// Every stroke, in draw order (highlights first).
    pub fn strokes(&self) -> Vec<StrokeView> {
        self.editor()
            .strokes()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    /// Commits a finished stroke. One undo step.
    pub fn add_stroke(
        &self,
        style: StrokeStyle,
        points: Vec<InkPoint>,
    ) -> Result<StrokeView, InksteadError> {
        let style = style.to_core()?;
        Ok(self.editor().add_stroke(style, core_points(points))?.into())
    }

    /// Whole-stroke eraser for one eraser motion (`radius` in pt). One undo
    /// step.
    pub fn erase_strokes_at(&self, path: Vec<InkPoint>, radius: f32) -> PageChange {
        self.editor()
            .erase_strokes_at(&path_points(path), f64::from(radius))
            .into()
    }

    /// Precise eraser for one eraser motion: cuts strokes where the eraser
    /// passed. One undo step.
    pub fn erase_partial(&self, path: Vec<InkPoint>, radius: f32) -> PageChange {
        self.editor()
            .erase_partial(&path_points(path), f64::from(radius))
            .into()
    }

    /// Ids of the strokes mostly inside the lasso (`x0, y0, x1, y1, ...` in
    /// pt).
    pub fn select_lasso(&self, polygon: Vec<f32>) -> Vec<String> {
        let polygon: Vec<(f64, f64)> = polygon
            .chunks_exact(2)
            .map(|p| (f64::from(p[0]), f64::from(p[1])))
            .collect();
        self.editor()
            .select_lasso(&polygon)
            .into_iter()
            .map(|id| id.to_string())
            .collect()
    }

    /// Moves or scales strokes. Call it once when the gesture ends; each
    /// call is one undo step.
    pub fn transform(&self, ids: Vec<String>, m: Affine) -> PageChange {
        let m = [m.a, m.b, m.c, m.d, m.tx, m.ty].map(f64::from);
        self.editor().transform(&stroke_ids(ids), &m).into()
    }

    /// Deletes strokes and (M4) objects by id. Locked objects stay. One
    /// undo step.
    pub fn delete(&self, ids: Vec<String>) -> PageChange {
        let sel = core::edit::Selection {
            strokes: stroke_ids(ids.clone()),
            objects: ids,
            locked_skipped: 0,
        };
        self.editor().delete_items(&sel).into()
    }

    /// Undoes the last step. A step that moved items to another page
    /// (M4) is undone on both pages.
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

    pub fn can_undo(&self) -> bool {
        self.editor().can_undo()
    }

    pub fn can_redo(&self) -> bool {
        self.editor().can_redo()
    }

    /// Writes the page (CRDT log, `.inkj`) and its SVG preview. Call it
    /// off the main thread, debounced after edits and when the app pauses.
    pub fn save(&self) -> Result<(), InksteadError> {
        // The editor is held only while the page is copied (about 1 ms on a full page); the files are
        // written after it is let go, so a pen-up on the main thread does not wait for them (#182).
        // Saves stay in order: a later copy is never overwritten by an earlier one.
        let _in_order = lock(&PAGE_SAVES);
        let pending = self.editor().begin_save();
        Ok(pending.write()?)
    }

    /// Applies the changes other devices made to this page since the last
    /// call (after a `Document` change for the notebook) and returns what
    /// to redraw. Empty when there are none.
    pub fn take_remote_change(&self) -> PageChange {
        self.editor()
            .take_remote_change()
            .map(Into::into)
            .unwrap_or_default()
    }
}
