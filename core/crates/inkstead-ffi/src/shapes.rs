// SPDX-License-Identifier: GPL-3.0-or-later

//! More shapes (PEN-33): the panel's groups, shapes made point by point,
//! handles and reshaping. The core holds the geometry; the apps draw what
//! these calls return.

use inkstead_core as core;

use crate::InksteadError;
use crate::canvas::ShapeFit;
use crate::ink::{InkPage, PageChange, invalid};

/// A group of the shape panel: `basic`, `lines` ("Lines and curves") or
/// `marks`, with its shapes in panel order.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ShapePanelGroup {
    pub id: String,
    pub kinds: Vec<String>,
}

/// The shape panel's groups (PEN-33).
#[uniffi::export]
pub fn shape_panel_groups() -> Vec<ShapePanelGroup> {
    core::shapes::PANEL_GROUPS
        .iter()
        .map(|(id, kinds)| ShapePanelGroup {
            id: (*id).into(),
            kinds: kinds.iter().map(|k| (*k).into()).collect(),
        })
        .collect()
}

/// The shapes new in M12, which the panel marks.
#[uniffi::export]
pub fn shape_new_kinds() -> Vec<String> {
    core::shapes::NEW_IN_M12
        .iter()
        .map(|k| (*k).into())
        .collect()
}

/// The core's name for a shape kind; the apps' own spellings (kebab case,
/// `wave`, `braces`, `closedPolyline`) are accepted.
#[uniffi::export]
pub fn canonical_shape_kind(kind: String) -> String {
    core::shapes::canonical_kind(&kind)
}

/// Polyline, closed polyline and curve are made point by point.
#[uniffi::export]
pub fn shape_is_point_kind(kind: String) -> bool {
    core::shapes::is_point_kind(&core::shapes::canonical_kind(&kind))
}

/// A point-by-point shape and whether its points were thinned (over 500:
/// say so once).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct PointShape {
    pub fit: ShapeFit,
    pub thinned: bool,
}

fn pairs(flat: &[f32]) -> Vec<(f64, f64)> {
    flat.chunks_exact(2)
        .map(|p| (f64::from(p[0]), f64::from(p[1])))
        .collect()
}

/// A polyline, closed polyline or curve through `points` (`x0, y0, x1,
/// y1, ...` in pt). `None` for fewer than two different points.
#[uniffi::export]
pub fn point_shape(kind: String, points: Vec<f32>, closed: bool) -> Option<PointShape> {
    core::shapes::point_shape(&kind, &pairs(&points), closed).map(|s| PointShape {
        fit: s.fit.into(),
        thinned: s.thinned,
    })
}

/// What a tap does while a point-by-point shape is made: `add`, `close`
/// (on the first point, with three or more) or `finish` (a double tap, or
/// on the last point).
#[uniffi::export]
pub fn point_shape_tap(points: Vec<f32>, x: f32, y: f32, double_tap: bool) -> String {
    match core::shapes::point_tap(&pairs(&points), (f64::from(x), f64::from(y)), double_tap) {
        core::shapes::PointTap::Add => "add",
        core::shapes::PointTap::Close => "close",
        core::shapes::PointTap::Finish => "finish",
    }
    .into()
}

/// One handle of a shape, in the shape's own coordinates.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ShapeHandle {
    pub id: String,
    pub x: f32,
    pub y: f32,
}

/// A shape after a handle drag, with what to show next to the pen:
/// `value_kind` is `none`, `percent` (a pie: "60 % · 40 %"),
/// `cornerRadius` ("Corner 40") or `periods` (a wave).
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ShapeHandleDrag {
    pub fit: ShapeFit,
    pub value_kind: String,
    pub value: f32,
}

fn params(params: &str) -> Option<core::shapes::Params> {
    core::shapes::ShapeFit {
        kind: String::new(),
        params: params.to_owned(),
        outline: Vec::new(),
    }
    .params_map()
}

/// The handles of a shape (its `params` JSON).
#[uniffi::export]
pub fn shape_handles(params_json: String) -> Vec<ShapeHandle> {
    params(&params_json)
        .map(|m| {
            core::shapes::handles::handles(&m)
                .into_iter()
                .map(|h| ShapeHandle {
                    id: h.id,
                    x: h.x as f32,
                    y: h.y as f32,
                })
                .collect()
        })
        .unwrap_or_default()
}

/// The handle within `radius` pt of a point, nearest first.
#[uniffi::export]
pub fn shape_handle_at(params_json: String, x: f32, y: f32, radius: f32) -> Option<String> {
    core::shapes::handles::handle_at(
        &params(&params_json)?,
        f64::from(x),
        f64::from(y),
        f64::from(radius),
    )
}

/// Moves handle `id` of a shape to `(x, y)`. `all` is the held finger on
/// a corner: every corner takes the radius.
#[uniffi::export]
pub fn drag_shape_handle(
    params_json: String,
    id: String,
    x: f32,
    y: f32,
    all: bool,
) -> Option<ShapeHandleDrag> {
    let d =
        core::shapes::handles::drag(&params(&params_json)?, &id, f64::from(x), f64::from(y), all)?;
    Some(ShapeHandleDrag {
        fit: d.fit.into(),
        value_kind: d.value_kind.as_str().into(),
        value: d.value as f32,
    })
}

/// An arc from `a` to `b` through `mid`.
#[uniffi::export]
pub fn arc_through(ax: f32, ay: f32, mx: f32, my: f32, bx: f32, by: f32) -> Option<ShapeFit> {
    let p = |x: f32, y: f32| (f64::from(x), f64::from(y));
    core::shapes::arc_through(p(ax, ay), p(mx, my), p(bx, by)).map(Into::into)
}

#[uniffi::export]
impl InkPage {
    /// A panel shape fitted to this page: a wave started on coordinate
    /// axes is drawn on them (PEN-33).
    pub fn fit_shape_to_page(&self, fit: ShapeFit) -> ShapeFit {
        self.editor().fit_to_page(&fit.into()).into()
    }

    /// Replaces a shape stroke's shape after a handle drag. One undo step.
    pub fn reshape(&self, id: String, fit: ShapeFit) -> Result<PageChange, InksteadError> {
        let id = core::StrokeId::parse(&id).map_err(invalid)?;
        Ok(self.editor().reshape(&id, &fit.into())?.into())
    }
}
