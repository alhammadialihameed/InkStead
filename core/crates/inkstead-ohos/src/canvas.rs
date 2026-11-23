// SPDX-License-Identifier: GPL-3.0-or-later

//! Advanced pen and canvas (M4): shapes, objects, selection, layers,
//! tidy-up tools, measuring, whiteboards and the outline.
//!
//! Numbers are f64 at the boundary, like the rest of the ink API; the core
//! works in f64. Selections, rectangles and transforms use the same
//! conventions as `ink.rs`.

// The file mirrors the UniFFI version line by line; conversions that are
// needed there (f32 to f64, Result types) are no-ops here.
#![allow(
    clippy::needless_question_mark,
    clippy::useless_conversion,
    clippy::map_identity,
    clippy::redundant_field_names
)]

use inkstead_core as core;
use inkstead_core::edit::{erase, objects as edit_objects, pen, select};

use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::Js;
use crate::ink::{
    Affine, InkNotebook, InkPage, InkPoint, PageChange, PageSummary, PenTool, Rect, StrokeView,
    core_points, invalid, lock, path_points, stroke_ids,
};

#[napi(string_enum = "lowercase")]
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum LineStyle {
    Solid,
    Dashed,
    Dotted,
}

impl From<LineStyle> for core::ink::LineStyle {
    fn from(s: LineStyle) -> Self {
        match s {
            LineStyle::Solid => core::ink::LineStyle::Solid,
            LineStyle::Dashed => core::ink::LineStyle::Dashed,
            LineStyle::Dotted => core::ink::LineStyle::Dotted,
        }
    }
}

/// The full pen of M4: tool, color, width and the extra settings.
///
/// - `opacity`: 0 to 1 on top of the color's alpha.
/// - `nib_angle` (degrees) and `ratio` (thick to thin): calligraphy only.
/// - `fill`: fill color of closed shapes, `#RRGGBBAA`.
/// - `heads`: arrowheads of lines, `none`, `start`, `end` or `both`, with
///   an optional `:open`, `:closed` or `:circle`; empty for the default.
/// - `pattern`: tape pattern, `solid`, `stripes`, `dots`, `checks` or
///   `washi`; empty for none.
#[napi(object)]
pub struct PenStyle {
    pub tool: PenTool,
    pub color: String,
    pub width: f64,
    pub line_style: LineStyle,
    pub opacity: f64,
    pub nib_angle: f64,
    pub ratio: f64,
    pub fill: Option<String>,
    pub heads: String,
    pub pattern: String,
    /// Watercolor (PEN-34): how wet, 0 (dry) to 1 (very wet); medium when
    /// missing.
    pub wetness: Option<f64>,
    /// Watercolor: the paper texture; on when missing.
    pub texture: Option<bool>,
}

impl PenStyle {
    pub(crate) fn to_core(&self) -> Result<(core::ink::StrokeStyle, pen::PenExtras)> {
        let color = core::ink::Color::parse(&self.color).map_err(invalid).js()?;
        if !(self.width.is_finite() && self.width > 0.0) {
            return Err(invalid("stroke width must be positive"));
        }
        let mut style = core::ink::StrokeStyle::for_pen(self.tool.into(), color, self.width);
        style.line_style = self.line_style.into();
        if self.opacity.is_finite() && self.opacity >= 0.0 && self.opacity < 1.0 {
            style.opacity = Some(self.opacity);
        }
        if matches!(self.tool, PenTool::Calligraphy) {
            if self.nib_angle.is_finite() {
                style
                    .brush
                    .extra
                    .insert("nibAngle".into(), core::objects::num(self.nib_angle));
            }
            if self.ratio.is_finite() && self.ratio >= 1.0 {
                style
                    .brush
                    .extra
                    .insert("ratio".into(), core::objects::num(self.ratio));
            }
        }
        if matches!(self.tool, PenTool::Watercolor) {
            if let Some(w) = self.wetness.filter(|w| w.is_finite()) {
                style
                    .brush
                    .extra
                    .insert("wetness".into(), core::objects::num(w.clamp(0.0, 1.0)));
            }
            style
                .brush
                .extra
                .insert("texture".into(), self.texture.unwrap_or(true).into());
        }
        let fill = match &self.fill {
            Some(f) if !f.is_empty() => Some(
                core::ink::Color::parse(f)
                    .map_err(invalid)
                    .js()?
                    .as_str()
                    .to_owned(),
            ),
            _ => None,
        };
        let extras = pen::PenExtras {
            fill,
            heads: (!self.heads.is_empty()).then(|| self.heads.clone()),
            pattern: (matches!(self.tool, PenTool::Tape) && !self.pattern.is_empty())
                .then(|| self.pattern.clone()),
        };
        Ok((style, extras))
    }
}

/// A recognized or drawn shape. `params` is the shape's JSON (its
/// `shape` object in the page file); `outline` is the shape's centerline
/// (`x0, y0, x1, y1, ...` in pt) to stroke while the user adjusts it.
#[napi(object)]
pub struct ShapeFit {
    pub kind: String,
    pub params: String,
    pub outline: Vec<f64>,
}

impl From<core::shapes::ShapeFit> for ShapeFit {
    fn from(f: core::shapes::ShapeFit) -> Self {
        ShapeFit {
            kind: f.kind,
            params: f.params,
            outline: f.outline.into_iter().map(f64::from).collect(),
        }
    }
}

impl From<ShapeFit> for core::shapes::ShapeFit {
    fn from(f: ShapeFit) -> Self {
        core::shapes::ShapeFit {
            kind: f.kind,
            params: f.params,
            outline: f.outline.into_iter().map(|v| v as f32).collect(),
        }
    }
}

/// Recognizes a shape in a finished stroke (hold-to-shape, PEN-18).
/// `always` skips the minimum size and returns the best fit even when it
/// is a poor one (the explicit "Make shape" command).
#[napi]
pub fn recognize_shape(style: PenStyle, points: Vec<InkPoint>, always: bool) -> Option<ShapeFit> {
    let (style, _) = style.to_core().ok()?;
    core::shapes::recognize::recognize(&style, &core_points(&points), always).map(Into::into)
}

/// Moves the free end (or corner) of a shape while the pen is still down
/// after recognition: the shape follows the pen to `(x, y)`.
#[napi]
pub fn adjust_shape(fit: ShapeFit, x: f64, y: f64) -> ShapeFit {
    core::shapes::adjust_shape(&fit.into(), x, y).into()
}

/// A shape from the shapes panel (PEN-19), fitted into `rect`. An unknown
/// kind gives a rectangle.
#[napi]
pub fn panel_shape(kind: String, rect: Rect) -> ShapeFit {
    let r = (rect.x, rect.y, rect.width, rect.height);
    core::shapes::panel_shape(&kind, r)
        .or_else(|| core::shapes::panel_shape("rect", r))
        .map(Into::into)
        .unwrap_or(ShapeFit {
            kind: "rect".into(),
            params: "{}".into(),
            outline: Vec::new(),
        })
}

/// Snaps a ruler angle: to the nearest 15 degrees within 2 degrees,
/// otherwise to 0.1 degree.
#[napi]
pub fn snap_ruler_angle(deg: f64) -> f64 {
    core::measure::snap_ruler_angle(deg)
}

/// An SVG picture of a copied fragment, for the paste preview and for
/// other apps.
#[napi]
pub fn fragment_svg(fragment: String) -> Result<String> {
    Ok(core::edit::fragment::fragment_svg(&fragment).js()?)
}

#[napi(object)]
pub struct MirrorAxis {
    /// `vertical`, `horizontal`, `both` or `radial:N`.
    pub kind: String,
    pub x: f64,
    pub y: f64,
    pub angle_deg: f64,
}

#[napi(object)]
pub struct RulerPose {
    /// `ruler`, `setsquare` or `protractor`.
    pub kind: String,
    pub x: f64,
    pub y: f64,
    pub angle_deg: f64,
    pub scale: f64,
}

impl RulerPose {
    fn to_core(&self) -> core::measure::RulerPose {
        core::measure::RulerPose {
            kind: self.kind.clone(),
            x: self.x,
            y: self.y,
            angle_deg: self.angle_deg,
            scale: self.scale,
        }
    }
}

fn flat(points: &[(f64, f64)]) -> Vec<f64> {
    points.iter().flat_map(|p| [p.0, p.1]).collect()
}

/// The tool's body in page points as x, y pairs (#168). Draw and hit-test
/// exactly this: its edges are the ones a stroke snaps to. The first two
/// points are the measuring edge.
#[napi]
pub fn ruler_outline(pose: RulerPose) -> Vec<f64> {
    flat(&core::measure::outline(&pose.to_core()))
}

/// The pose turned to `angle_deg` around the middle of the tool.
#[napi]
pub fn ruler_turned(pose: RulerPose, angle_deg: f64) -> RulerPose {
    let t = core::measure::turned(&pose.to_core(), angle_deg);
    RulerPose {
        kind: t.kind,
        x: t.x,
        y: t.y,
        angle_deg: t.angle_deg,
        scale: t.scale,
    }
}

/// What a stroke drawn so far becomes along the tool: the ruled
/// centerline as x, y pairs, or empty when it is not along an edge.
#[napi]
pub fn ruler_stroke(points: Vec<f64>, pose: RulerPose) -> Vec<f64> {
    let pts: Vec<(f64, f64)> = points.chunks_exact(2).map(|p| (p[0], p[1])).collect();
    core::measure::rule(&pts, &pose.to_core()).map_or_else(Vec::new, |r| flat(&r.centerline()))
}

#[napi(object)]
pub struct CommitOptions {
    /// Scribble-to-erase is on.
    pub scribble: bool,
    pub mirror: Option<MirrorAxis>,
    /// The ruler on screen; strokes near its edge snap to it.
    pub ruler: Option<RulerPose>,
    /// The id the new stroke gets, from `new_stroke_id` at pen-down, so the
    /// wet stroke already shows the pencil's grain (pencil T3). Empty: the
    /// core makes one.
    pub id: Option<String>,
}

/// A fresh stroke id, for the stroke the pen starts (pencil T3): its grain
/// seed while it is written, and its id once committed with it.
#[napi]
pub fn new_stroke_id() -> String {
    core::ids::StrokeId::generate().to_string()
}

impl CommitOptions {
    fn to_core(&self) -> pen::CommitOptions {
        pen::CommitOptions {
            scribble: self.scribble,
            mirror: self.mirror.as_ref().map(|m| pen::MirrorAxis {
                kind: m.kind.clone(),
                x: m.x,
                y: m.y,
                angle_deg: m.angle_deg,
            }),
            ruler: self.ruler.as_ref().map(RulerPose::to_core),
            id: self
                .id
                .as_deref()
                .and_then(|id| core::ids::StrokeId::parse(id).ok()),
        }
    }
}

/// What a pen stroke became: `stroke`, `scribble` (it erased what it
/// covered), `ruled` (snapped to the ruler) or `check` (it ticked a
/// checkbox). `length_pt` is the length of a ruled line, for the label.
#[napi(object)]
pub struct CommitResult {
    pub change: PageChange,
    pub kind: String,
    pub length_pt: f64,
}

impl From<pen::CommitResult> for CommitResult {
    fn from(r: pen::CommitResult) -> Self {
        CommitResult {
            change: r.change.into(),
            kind: r.kind,
            length_pt: r.length_pt,
        }
    }
}

/// A measurement: `length` (cm), `angle` (degrees), `area` (cm²) or
/// `perimeter` (cm). `label` is ready to show.
#[napi(object)]
pub struct Measurement {
    pub kind: String,
    pub value: f64,
    pub label: String,
}

#[napi(string_enum = "lowercase")]
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum ObjectKind {
    Text,
    Table,
    Image,
    Sticker,
    Link,
    LinkCard,
    Frame,
    Connector,
    Checkbox,
    Unknown,
}

impl From<core::objects::ObjectKind> for ObjectKind {
    fn from(k: core::objects::ObjectKind) -> Self {
        use core::objects::ObjectKind as K;
        match k {
            K::Text => ObjectKind::Text,
            K::Table => ObjectKind::Table,
            K::Image => ObjectKind::Image,
            K::Sticker => ObjectKind::Sticker,
            K::Link => ObjectKind::Link,
            K::LinkCard => ObjectKind::LinkCard,
            K::Frame => ObjectKind::Frame,
            K::Connector => ObjectKind::Connector,
            K::Checkbox => ObjectKind::Checkbox,
            // M5 formulas and graphs and M10 fills reach the apps as
            // `unknown` with their `type` in the JSON (a fill also has its
            // outline in `path`), so older app code keeps compiling.
            // M12 sticky notes (PAG-26) too.
            K::Math | K::Graph | K::Fill | K::Sticky | K::Video | K::Unknown => ObjectKind::Unknown,
        }
    }
}

/// Where ink written while a video played was in the video (PAG-27).
#[napi(object)]
pub struct VideoTime {
    pub media: String,
    pub at_ms: f64,
}

/// An object on a page: text box, table, image, sticker, link, frame,
/// connector or checkbox. `w`/`h` below 0 mean the box grows with its
/// content. `json` is the whole object as stored; `path` is the routed
/// line of a connector.
#[napi(object)]
pub struct CanvasObject {
    pub id: String,
    pub kind: ObjectKind,
    pub layer: String,
    pub z: String,
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
    pub rot: f64,
    pub locked: bool,
    pub group: Option<String>,
    pub link: Option<String>,
    pub json: String,
    pub path: Vec<f64>,
}

impl From<core::objects::CanvasObject> for CanvasObject {
    fn from(o: core::objects::CanvasObject) -> Self {
        CanvasObject {
            id: o.id,
            kind: o.kind.into(),
            layer: o.layer,
            z: o.z,
            x: o.x,
            y: o.y,
            w: o.w,
            h: o.h,
            rot: o.rot,
            locked: o.locked,
            group: o.group,
            link: o.link,
            json: o.json,
            path: o.path.into_iter().map(f64::from).collect(),
        }
    }
}

#[napi(object)]
pub struct Anchor {
    pub name: String,
    pub x: f64,
    pub y: f64,
}

/// One end of a connector: attached to an object (or shape stroke) at an
/// anchor, or free at `(x, y)`. An empty anchor picks the nearest one.
#[napi(object)]
pub struct ConnectorEnd {
    pub object_id: Option<String>,
    pub anchor: String,
    pub x: f64,
    pub y: f64,
}

impl ConnectorEnd {
    fn to_core(&self) -> edit_objects::ConnectorEnd {
        edit_objects::ConnectorEnd {
            object_id: self.object_id.clone().filter(|s| !s.is_empty()),
            anchor: self.anchor.clone(),
            x: self.x,
            y: self.y,
        }
    }
}

/// What the lasso picks up.
#[napi(object)]
pub struct SelectKinds {
    pub ink: bool,
    pub highlights: bool,
    pub shapes: bool,
    pub tape: bool,
    pub images: bool,
    pub text: bool,
    pub stickers: bool,
}

impl From<SelectKinds> for select::SelectKinds {
    fn from(k: SelectKinds) -> Self {
        select::SelectKinds {
            ink: k.ink,
            highlights: k.highlights,
            shapes: k.shapes,
            tape: k.tape,
            images: k.images,
            text: k.text,
            stickers: k.stickers,
        }
    }
}

/// Selected strokes and objects. `locked_skipped` counts locked items the
/// lasso left out.
#[napi(object)]
#[derive(Default)]
pub struct Selection {
    pub strokes: Vec<String>,
    pub objects: Vec<String>,
    pub locked_skipped: u32,
}

impl From<core::edit::Selection> for Selection {
    fn from(s: core::edit::Selection) -> Self {
        Selection {
            strokes: s.strokes.into_iter().map(|id| id.to_string()).collect(),
            objects: s.objects,
            locked_skipped: s.locked_skipped,
        }
    }
}

impl Selection {
    pub(crate) fn to_core(&self) -> core::edit::Selection {
        core::edit::Selection {
            strokes: stroke_ids(&self.strokes),
            objects: self.objects.clone(),
            locked_skipped: self.locked_skipped,
        }
    }
}

/// Where a dragged selection snaps: the corrected offset, the guide lines
/// to show (`x0, y0, x1, y1` per line) and the equal spacing found, if any.
#[napi(object)]
pub struct SnapResult {
    pub dx: f64,
    pub dy: f64,
    pub guides: Vec<f64>,
    pub spacing: Option<f64>,
}

/// Which strokes an eraser touches. `color` matches similar colors;
/// `layer` limits it to one layer.
#[napi(object)]
pub struct EraseFilter {
    pub ink: bool,
    pub highlights: bool,
    pub shapes: bool,
    pub tape: bool,
    pub color: Option<String>,
    pub layer: Option<String>,
}

impl EraseFilter {
    pub(crate) fn to_core(&self) -> erase::EraseFilter {
        erase::EraseFilter {
            ink: self.ink,
            highlights: self.highlights,
            shapes: self.shapes,
            tape: self.tape,
            color: self.color.clone().filter(|c| !c.is_empty()),
            layer: self
                .layer
                .as_deref()
                .and_then(|l| core::LayerId::parse(l).ok()),
        }
    }
}

#[napi(object)]
pub struct LayerInfo {
    pub id: String,
    pub name: String,
    pub order: String,
    pub visible: bool,
    pub locked: bool,
    pub opacity: f64,
    /// Hidden on the page the list was asked for.
    pub hidden_on_page: bool,
    /// When the layer was deleted (Unix ms); it can be restored for 30
    /// days.
    pub deleted_at_ms: Option<i64>,
}

impl From<core::layers::LayerInfo> for LayerInfo {
    fn from(l: core::layers::LayerInfo) -> Self {
        LayerInfo {
            id: l.id,
            name: l.name,
            order: l.order,
            visible: l.visible,
            locked: l.locked,
            opacity: l.opacity,
            hidden_on_page: l.hidden_on_page,
            deleted_at_ms: l.deleted_at,
        }
    }
}

impl LayerInfo {
    fn to_core(&self) -> core::layers::LayerInfo {
        core::layers::LayerInfo {
            id: self.id.clone(),
            name: self.name.clone(),
            order: self.order.clone(),
            visible: self.visible,
            locked: self.locked,
            opacity: self.opacity,
            hidden_on_page: self.hidden_on_page,
            deleted_at: self.deleted_at_ms,
        }
    }
}

/// An outline heading. `parent` is empty at the top level.
#[napi(object)]
pub struct OutlineItem {
    pub id: String,
    pub title: String,
    pub page_id: String,
    pub y: f64,
    pub parent: String,
    pub order: String,
    pub page_deleted: bool,
}

impl From<core::outline::OutlineItem> for OutlineItem {
    fn from(o: core::outline::OutlineItem) -> Self {
        OutlineItem {
            id: o.id,
            title: o.title,
            page_id: o.page_id,
            y: o.y,
            parent: o.parent.unwrap_or_default(),
            order: o.order,
            page_deleted: o.page_deleted,
        }
    }
}

impl OutlineItem {
    fn to_core(&self) -> core::outline::OutlineItem {
        core::outline::OutlineItem {
            id: self.id.clone(),
            title: self.title.clone(),
            page_id: self.page_id.clone(),
            y: self.y,
            parent: (!self.parent.is_empty()).then(|| self.parent.clone()),
            order: self.order.clone(),
            page_deleted: self.page_deleted,
        }
    }
}

fn rect4(r: Rect) -> [f64; 4] {
    let (x, y) = (r.x, r.y);
    [x, y, x + r.width, y + r.height]
}

fn rect_of(b: [f64; 4]) -> Rect {
    Rect {
        x: b[0],
        y: b[1],
        width: (b[2] - b[0]),
        height: (b[3] - b[1]),
    }
}

fn affine(m: Affine) -> [f64; 6] {
    [m.a, m.b, m.c, m.d, m.tx, m.ty].map(f64::from)
}

fn polygon(points: Vec<f64>) -> Vec<(f64, f64)> {
    points
        .chunks_exact(2)
        .filter(|p| p[0].is_finite() && p[1].is_finite())
        .map(|p| (f64::from(p[0]), f64::from(p[1])))
        .collect()
}

fn layer_id(id: &str) -> Result<core::LayerId> {
    core::LayerId::parse(id).map_err(invalid)
}

fn views(v: Vec<core::StrokeView>) -> Vec<StrokeView> {
    v.into_iter().map(Into::into).collect()
}

#[napi]
impl InkPage {
    #[napi]
    /// Commits a pen stroke with the M4 options (shapes, scribble, ruler,
    /// mirror, tape, check marks). One undo step.
    pub fn commit(
        &self,
        style: PenStyle,
        points: Vec<InkPoint>,
        opts: CommitOptions,
    ) -> Result<CommitResult> {
        let (style, extras) = style.to_core().js()?;
        Ok(self
            .editor()
            .commit_stroke(style, &extras, core_points(&points), &opts.to_core())
            .js()?
            .into())
    }

    #[napi]
    /// Adds a recognized or panel shape. One undo step.
    pub fn add_shape(&self, style: PenStyle, fit: ShapeFit) -> Result<PageChange> {
        let (style, extras) = style.to_core().js()?;
        Ok(self
            .editor()
            .add_shape(style, &extras, &fit.into())
            .js()?
            .into())
    }

    #[napi]
    /// Measures strokes: one line (length), two lines (angle) or a closed
    /// shape (area and perimeter). `scale` multiplies lengths (1 = real
    /// size).
    pub fn measure(&self, ids: Vec<String>, scale: f64) -> Option<Measurement> {
        self.editor()
            .measure_strokes(&stroke_ids(&ids), scale)
            .map(|m| Measurement {
                kind: m.kind,
                value: m.value,
                label: m.label,
            })
    }

    #[napi]
    /// Every object, in draw order.
    pub fn objects(&self) -> Vec<CanvasObject> {
        self.editor()
            .objects()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    /// The objects that touch `rect` (for large whiteboards).
    pub fn objects_in(&self, rect: Rect) -> Vec<CanvasObject> {
        self.editor()
            .objects_in(rect4(rect))
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    /// The strokes that touch `rect`, in draw order.
    pub fn strokes_in(&self, rect: Rect) -> Vec<StrokeView> {
        views(self.editor().strokes_in(rect4(rect)))
    }

    #[napi]
    /// Adds an object from its JSON (`type` and the fields of that type;
    /// id, layer and z are filled in). One undo step.
    pub fn add_object(&self, json: String) -> Result<CanvasObject> {
        Ok(self.editor().add_object(&json).js()?.into())
    }

    #[napi]
    /// Changes an object with a JSON merge patch. One undo step.
    pub fn update_object(&self, id: String, patch: String) -> Result<PageChange> {
        Ok(self.editor().update_object(&id, &patch).js()?.into())
    }

    #[napi]
    /// The plain text of a text box, link, checkbox label or table cell
    /// (`cell` as `row:col` ids).
    pub fn object_text(&self, id: String, cell: Option<String>) -> Result<String> {
        Ok(self.editor().object_text(&id, cell.as_deref()).js()?)
    }

    #[napi]
    /// Replaces `len` UTF-16 units at `start` with `text`. Typing within
    /// 1.5 s is one undo step.
    pub fn edit_object_text(
        &self,
        id: String,
        cell: Option<String>,
        start: u32,
        len: u32,
        text: String,
    ) -> Result<PageChange> {
        Ok(self
            .editor()
            .edit_object_text(&id, cell.as_deref(), start, len, &text)
            .js()?
            .into())
    }

    #[napi]
    /// Changes a table: `insertRow`, `insertCol`, `deleteRow`,
    /// `deleteCol`, `moveRow` or `moveCol` (`to` for moves). One undo
    /// step.
    pub fn table_edit(&self, id: String, op: String, index: u32, to: u32) -> Result<PageChange> {
        Ok(self.editor().table_edit(&id, &op, index, to).js()?.into())
    }

    #[napi]
    pub fn table_markdown(&self, id: String) -> Result<String> {
        Ok(self.editor().table_markdown(&id).js()?)
    }

    #[napi]
    pub fn table_tsv(&self, id: String) -> Result<String> {
        Ok(self.editor().table_tsv(&id).js()?)
    }

    #[napi]
    /// Ticks or clears a checkbox. One undo step.
    pub fn toggle_checkbox(&self, id: String) -> Result<PageChange> {
        Ok(self.editor().toggle_checkbox(&id).js()?.into())
    }

    #[napi]
    /// Ungroup on a sticky note (PAG-26): its text and pictures become
    /// loose objects, its ink loose ink, in place. One undo step.
    pub fn ungroup_sticky(&self, id: String) -> Result<PageChange> {
        Ok(self.editor().ungroup_sticky(&id).js()?.into())
    }

    #[napi]
    /// A video on this page plays from `at_ms` (PAG-27): ink written from
    /// now on is tied to its time. Null when it paused or stopped.
    pub fn set_video_playing(&self, media: Option<String>, at_ms: f64) {
        self.editor()
            .set_video_playing(media.as_deref(), at_ms.max(0.0) as u64);
    }

    #[napi]
    /// The video time of the ink at a tap (pt), within `r`.
    pub fn video_time_at(&self, x: f64, y: f64, r: f64) -> Option<VideoTime> {
        self.editor().video_time_at(x, y, r).map(|t| VideoTime {
            media: t.media,
            at_ms: t.at as f64,
        })
    }

    #[napi]
    /// Connector anchors of an object or shape stroke.
    pub fn anchors(&self, id: String) -> Vec<Anchor> {
        self.editor()
            .anchors(&id)
            .into_iter()
            .map(|(name, x, y)| Anchor { name, x: x, y: y })
            .collect()
    }

    #[napi]
    /// Adds a connector. `route`: `straight`, `elbow` or `curved`;
    /// `heads` as in `PenStyle`. One undo step.
    pub fn connect(
        &self,
        from: ConnectorEnd,
        to: ConnectorEnd,
        route: String,
        heads: String,
    ) -> Result<CanvasObject> {
        Ok(self
            .editor()
            .connect(&from.to_core(), &to.to_core(), &route, &heads)
            .js()?
            .into())
    }

    #[napi]
    /// Mermaid flowchart text of the selected shapes and connectors.
    pub fn mermaid(&self, sel: Selection) -> String {
        self.editor().mermaid(&sel.to_core())
    }

    #[napi]
    /// Lasso selection (`x0, y0, x1, y1, ...`). `mostly`: an item counts
    /// when most of it is inside, otherwise when it touches.
    pub fn select(&self, polygon: Vec<f64>, mostly: bool, kinds: SelectKinds) -> Selection {
        self.editor()
            .select(&self::polygon(polygon), mostly, kinds.into())
            .into()
    }

    #[napi]
    pub fn select_rect(&self, rect: Rect, mostly: bool, kinds: SelectKinds) -> Selection {
        self.editor()
            .select_rect(rect4(rect), mostly, kinds.into())
            .into()
    }

    #[napi]
    /// The topmost item within `r` of a point, with its group.
    pub fn hit(&self, x: f64, y: f64, r: f64) -> Selection {
        self.editor().hit(x, y, r).into()
    }

    #[napi]
    /// A stroke with its mirror images.
    pub fn mirror_group(&self, id: String) -> Selection {
        match core::StrokeId::parse(&id) {
            Ok(id) => self.editor().mirror_group(&id).into(),
            Err(_) => Selection::default(),
        }
    }

    #[napi]
    /// Moves, scales or rotates strokes and objects. One undo step.
    pub fn transform_items(&self, sel: Selection, m: Affine) -> PageChange {
        self.editor()
            .transform_items(&sel.to_core(), &affine(m))
            .into()
    }

    #[napi]
    /// `front`, `back`, `forward` or `backward`. One undo step.
    pub fn reorder(&self, sel: Selection, op: String) -> Result<PageChange> {
        Ok(self.editor().reorder(&sel.to_core(), &op).js()?.into())
    }

    #[napi]
    /// Groups the selection; returns the group id.
    pub fn group(&self, sel: Selection) -> Result<String> {
        Ok(self.editor().group(&sel.to_core()).js()?.0)
    }

    #[napi]
    pub fn ungroup(&self, id: String) -> PageChange {
        self.editor().ungroup(&id).into()
    }

    #[napi]
    /// Locks or unlocks the selected objects in place.
    pub fn set_locked(&self, sel: Selection, locked: bool) -> PageChange {
        self.editor()
            .set_objects_locked(&sel.objects, locked)
            .into()
    }

    #[napi]
    /// Recolors and/or changes the width of the selection. One undo step.
    pub fn set_style(
        &self,
        sel: Selection,
        color: Option<String>,
        width: Option<f64>,
    ) -> Result<PageChange> {
        Ok(self
            .editor()
            .set_style(&sel.to_core(), color.as_deref(), width.map(f64::from))
            .js()?
            .into())
    }

    #[napi]
    pub fn move_to_layer(&self, sel: Selection, layer_id: String) -> Result<PageChange> {
        let layer = self::layer_id(&layer_id).js()?;
        Ok(self
            .editor()
            .move_to_layer(&sel.to_core(), &layer)
            .js()?
            .into())
    }

    #[napi]
    /// The layer new ink goes to on this page.
    pub fn set_active_layer(&self, layer_id: String) -> Result<()> {
        let layer = self::layer_id(&layer_id).js()?;
        self.editor().set_active_layer(layer);
        Ok(())
    }

    #[napi]
    /// Snaps a drag of the selection by `(dx, dy)` to the grid and/or to
    /// other objects.
    pub fn snap(&self, sel: Selection, dx: f64, dy: f64, grid: bool, objects: bool) -> SnapResult {
        let r = self.editor().snap(&sel.to_core(), dx, dy, grid, objects);
        SnapResult {
            dx: r.dx,
            dy: r.dy,
            guides: r.guides.into_iter().map(|g| g).collect(),
            spacing: r.spacing.map(|s| s),
        }
    }

    #[napi]
    /// `left`, `center`, `right`, `top`, `middle` or `bottom`. One undo
    /// step.
    pub fn align(&self, sel: Selection, how: String) -> Result<PageChange> {
        Ok(self.editor().align(&sel.to_core(), &how).js()?.into())
    }

    #[napi]
    /// `horizontal` or `vertical`. One undo step.
    pub fn distribute(&self, sel: Selection, axis: String) -> Result<PageChange> {
        Ok(self.editor().distribute(&sel.to_core(), &axis).js()?.into())
    }

    #[napi]
    /// Straightens handwriting onto its line. One undo step.
    pub fn straighten(&self, sel: Selection) -> PageChange {
        self.editor().straighten(&sel.to_core()).into()
    }

    #[napi]
    /// Reflows handwritten words to `width` pt; `rtl` overrides the
    /// detected direction. One undo step.
    pub fn reflow(&self, sel: Selection, width: f64, rtl: Option<bool>) -> PageChange {
        self.editor().reflow(&sel.to_core(), width, rtl).into()
    }

    #[napi]
    /// Neatens handwriting by `amount` (0 to 1). One undo step.
    pub fn restyle(&self, sel: Selection, amount: f64) -> PageChange {
        self.editor().restyle(&sel.to_core(), amount).into()
    }

    #[napi]
    /// What `restyle` would draw, without changing the page.
    pub fn restyle_preview(&self, sel: Selection, amount: f64) -> Vec<StrokeView> {
        views(self.editor().restyle_preview(&sel.to_core(), amount))
    }

    #[napi]
    /// Puts restyled or straightened strokes back exactly as written.
    pub fn restore_original(&self, sel: Selection) -> PageChange {
        self.editor().restore_original(&sel.to_core()).into()
    }

    #[napi]
    pub fn erase_strokes_filtered(
        &self,
        path: Vec<InkPoint>,
        radius: f64,
        filter: EraseFilter,
    ) -> PageChange {
        self.editor()
            .erase_strokes_filtered(&path_points(&path), radius, &filter.to_core())
            .into()
    }

    #[napi]
    pub fn erase_partial_filtered(
        &self,
        path: Vec<InkPoint>,
        radius: f64,
        filter: EraseFilter,
    ) -> PageChange {
        self.editor()
            .erase_partial_filtered(&path_points(&path), radius, &filter.to_core())
            .into()
    }

    #[napi]
    /// Erases every stroke on the page that passes the filter. One undo
    /// step.
    pub fn erase_all(&self, filter: EraseFilter) -> PageChange {
        self.editor().erase_all(&filter.to_core()).into()
    }

    #[napi]
    pub fn count_matching(&self, filter: EraseFilter) -> u32 {
        self.editor().count_matching(&filter.to_core())
    }

    #[napi]
    /// Copies the selection as an `.inkj` fragment (clipboard type
    /// `org.inkstead.inkj`).
    pub fn copy(&self, sel: Selection) -> String {
        self.editor().copy(&sel.to_core())
    }

    #[napi]
    /// Pastes a fragment with its top left corner at `(x, y)`. One undo
    /// step.
    pub fn paste(&self, fragment: String, x: f64, y: f64) -> Result<PageChange> {
        Ok(self.editor().paste(&fragment, x, y).js()?.into())
    }

    #[napi]
    /// The box around everything on the page (zero size when empty).
    pub fn content_bounds(&self) -> Rect {
        rect_of(self.editor().content_bounds().unwrap_or([0.0; 4]))
    }

    #[napi]
    /// A small SVG map of the content and frames, for the whiteboard
    /// minimap.
    pub fn minimap_svg(&self) -> String {
        self.editor().minimap_svg()
    }
}

#[napi]
impl InkNotebook {
    #[napi]
    /// The layers, bottom first, as seen on one page. Deleted layers that
    /// can still be restored are included.
    pub fn layers(&self, page_id: String) -> Result<Vec<LayerInfo>> {
        let id = crate::ink::page_id(&page_id).js()?;
        Ok(lock(&self.inner)
            .layer_infos(&id)
            .into_iter()
            .map(Into::into)
            .collect())
    }

    #[napi]
    /// Adds a layer above `above` (on top when `None`).
    pub fn add_layer(&self, name: String, above: Option<String>) -> Result<LayerInfo> {
        Ok(lock(&self.inner)
            .add_layer(&name, above.as_deref())
            .js()?
            .into())
    }

    #[napi]
    /// Renames a layer or changes its visibility, lock or opacity.
    pub fn update_layer(&self, info: LayerInfo) -> Result<()> {
        Ok(lock(&self.inner).update_layer(&info.to_core()).js()?)
    }

    #[napi]
    pub fn set_layer_hidden_on(&self, id: String, page_id: String, hidden: bool) -> Result<()> {
        let page = crate::ink::page_id(&page_id).js()?;
        Ok(lock(&self.inner)
            .set_layer_hidden_on(&id, &page, hidden)
            .js()?)
    }

    #[napi]
    pub fn move_layer(&self, id: String, to: u32) -> Result<()> {
        Ok(lock(&self.inner).move_layer(&id, to as usize).js()?)
    }

    #[napi]
    pub fn duplicate_layer(&self, id: String) -> Result<LayerInfo> {
        Ok(lock(&self.inner).duplicate_layer(&id).js()?.into())
    }

    #[napi]
    /// Deletes a layer; it can be restored for 30 days.
    pub fn delete_layer(&self, id: String) -> Result<()> {
        Ok(lock(&self.inner).delete_layer(&id).js()?)
    }

    #[napi]
    pub fn restore_layer(&self, id: String) -> Result<()> {
        Ok(lock(&self.inner).restore_layer(&id).js()?)
    }

    #[napi]
    pub fn merge_layer_down(&self, id: String) -> Result<()> {
        Ok(lock(&self.inner).merge_layer_down(&id).js()?)
    }

    #[napi]
    /// Moves a selection to another page ("Move to page"), applying `m`.
    /// One undo step on each page. Returns the change on `from_page`.
    pub fn move_items(
        &self,
        from_page: String,
        sel: Selection,
        to_page: String,
        m: Affine,
    ) -> Result<PageChange> {
        let from = crate::ink::page_id(&from_page).js()?;
        let to = crate::ink::page_id(&to_page).js()?;
        Ok(lock(&self.inner)
            .move_items(&from, &sel.to_core(), &to, &affine(m))
            .js()?
            .into())
    }

    #[napi]
    /// Inserts `dy` pt of space at `y` (negative removes empty space).
    /// Returns the ids of the pages that changed.
    pub fn insert_space(
        &self,
        page_id: String,
        y: f64,
        dy: f64,
        push_to_next: bool,
    ) -> Result<Vec<String>> {
        let page = crate::ink::page_id(&page_id).js()?;
        Ok(lock(&self.inner)
            .insert_space(&page, y, dy, push_to_next)
            .js()?)
    }

    #[napi]
    pub fn set_page_locked(&self, page_id: String, locked: bool) -> Result<()> {
        let page = crate::ink::page_id(&page_id).js()?;
        Ok(lock(&self.inner).set_page_locked(&page, locked).js()?)
    }

    #[napi]
    /// The notebook opens in read mode.
    pub fn open_in_read(&self) -> bool {
        lock(&self.inner).open_in_read()
    }

    #[napi]
    pub fn set_open_in_read(&self, read: bool) -> Result<()> {
        Ok(lock(&self.inner).set_open_in_read(read).js()?)
    }

    /// How the pages follow each other (PAG-09): `vertical` or `horizontal`.
    #[napi]
    pub fn page_flow(&self) -> String {
        match lock(&self.inner).page_flow() {
            core::pageflow::FlowDirection::Horizontal => "horizontal",
            core::pageflow::FlowDirection::Vertical => "vertical",
        }
        .to_owned()
    }

    #[napi]
    pub fn set_page_flow(&self, flow: String) -> Result<()> {
        let flow = if flow == "horizontal" {
            core::pageflow::FlowDirection::Horizontal
        } else {
            core::pageflow::FlowDirection::Vertical
        };
        Ok(lock(&self.inner).set_page_flow(flow).js()?)
    }

    #[napi]
    /// Inserts a whiteboard page (no edges) at position `at`.
    pub fn add_whiteboard_page(&self, at: u32) -> Result<PageSummary> {
        Ok(lock(&self.inner)
            .add_whiteboard_page(at as usize)
            .js()?
            .into())
    }

    #[napi]
    pub fn outline(&self) -> Vec<OutlineItem> {
        lock(&self.inner)
            .outline()
            .into_iter()
            .map(Into::into)
            .collect()
    }

    #[napi]
    /// Adds a heading pointing at `y` on a page; `parent` empty for the
    /// top level.
    pub fn add_outline(
        &self,
        title: String,
        page_id: String,
        y: f64,
        parent: String,
    ) -> Result<OutlineItem> {
        let page = crate::ink::page_id(&page_id).js()?;
        let parent = (!parent.is_empty()).then_some(parent.as_str());
        Ok(lock(&self.inner)
            .add_outline(&title, &page, y, parent)
            .js()?
            .into())
    }

    #[napi]
    pub fn update_outline(&self, item: OutlineItem) -> Result<()> {
        Ok(lock(&self.inner).update_outline(&item.to_core()).js()?)
    }

    #[napi]
    /// Deletes a heading; its children move up a level.
    pub fn delete_outline(&self, id: String) -> Result<()> {
        Ok(lock(&self.inner).delete_outline(&id).js()?)
    }

    #[napi]
    pub fn sort_outline_by_page(&self) -> Result<()> {
        Ok(lock(&self.inner).sort_outline_by_page().js()?)
    }
}
