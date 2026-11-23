// SPDX-License-Identifier: GPL-3.0-or-later

//! More shapes (PEN-33): the panel's groups, shapes made point by point,
//! handles and reshaping. The core holds the geometry; the apps draw what
//! these calls return.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core as core;

use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::Js;
use crate::canvas::ShapeFit;
use crate::ink::{InkPage, PageChange, invalid};

/// A group of the shape panel: `basic`, `lines` ("Lines and curves") or
/// `marks`, with its shapes in panel order.
#[napi(object)]
pub struct ShapePanelGroup {
    pub id: String,
    pub kinds: Vec<String>,
}

/// The shape panel's groups (PEN-33).
#[napi]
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
#[napi]
pub fn shape_new_kinds() -> Vec<String> {
    core::shapes::NEW_IN_M12
        .iter()
        .map(|k| (*k).into())
        .collect()
}

/// The core's name for a shape kind; the apps' own spellings (kebab case,
/// `wave`, `braces`, `closedPolyline`) are accepted.
#[napi]
pub fn canonical_shape_kind(kind: String) -> String {
    core::shapes::canonical_kind(&kind)
}

/// Polyline, closed polyline and curve are made point by point.
#[napi]
pub fn shape_is_point_kind(kind: String) -> bool {
    core::shapes::is_point_kind(&core::shapes::canonical_kind(&kind))
}

/// A point-by-point shape and whether its points were thinned (over 500:
/// say so once).
#[napi(object)]
pub struct PointShape {
    pub fit: ShapeFit,
    pub thinned: bool,
}

fn pairs(flat: &[f64]) -> Vec<(f64, f64)> {
    flat.chunks_exact(2).map(|p| (p[0], p[1])).collect()
}

/// A polyline, closed polyline or curve through `points` (`x0, y0, x1,
/// y1, ...` in pt). `None` for fewer than two different points.
#[napi]
pub fn point_shape(kind: String, points: Vec<f64>, closed: bool) -> Option<PointShape> {
    core::shapes::point_shape(&kind, &pairs(&points), closed).map(|s| PointShape {
        fit: s.fit.into(),
        thinned: s.thinned,
    })
}

/// What a tap does while a point-by-point shape is made: `add`, `close`
/// (on the first point, with three or more) or `finish` (a double tap, or
/// on the last point).
#[napi]
pub fn point_shape_tap(points: Vec<f64>, x: f64, y: f64, double_tap: bool) -> String {
    match core::shapes::point_tap(&pairs(&points), (x, y), double_tap) {
        core::shapes::PointTap::Add => "add",
        core::shapes::PointTap::Close => "close",
        core::shapes::PointTap::Finish => "finish",
    }
    .into()
}

/// One handle of a shape, in the shape's own coordinates.
#[napi(object)]
pub struct ShapeHandle {
    pub id: String,
    pub x: f64,
    pub y: f64,
}

/// A shape after a handle drag, with what to show next to the pen:
/// `value_kind` is `none`, `percent` (a pie: "60 % · 40 %"),
/// `cornerRadius` ("Corner 40") or `periods` (a wave).
#[napi(object)]
pub struct ShapeHandleDrag {
    pub fit: ShapeFit,
    pub value_kind: String,
    pub value: f64,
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
#[napi]
pub fn shape_handles(params_json: String) -> Vec<ShapeHandle> {
    params(&params_json)
        .map(|m| {
            core::shapes::handles::handles(&m)
                .into_iter()
                .map(|h| ShapeHandle {
                    id: h.id,
                    x: h.x,
                    y: h.y,
                })
                .collect()
        })
        .unwrap_or_default()
}

/// The handle within `radius` pt of a point, nearest first.
#[napi]
pub fn shape_handle_at(params_json: String, x: f64, y: f64, radius: f64) -> Option<String> {
    core::shapes::handles::handle_at(&params(&params_json)?, x, y, radius)
}

/// Moves handle `id` of a shape to `(x, y)`. `all` is the held finger on
/// a corner: every corner takes the radius.
#[napi]
pub fn drag_shape_handle(
    params_json: String,
    id: String,
    x: f64,
    y: f64,
    all: bool,
) -> Option<ShapeHandleDrag> {
    let d = core::shapes::handles::drag(&params(&params_json)?, &id, x, y, all)?;
    Some(ShapeHandleDrag {
        fit: d.fit.into(),
        value_kind: d.value_kind.as_str().into(),
        value: d.value,
    })
}

/// An arc from `a` to `b` through `mid`.
#[napi]
pub fn arc_through(ax: f64, ay: f64, mx: f64, my: f64, bx: f64, by: f64) -> Option<ShapeFit> {
    core::shapes::arc_through((ax, ay), (mx, my), (bx, by)).map(Into::into)
}

#[napi]
impl InkPage {
    /// A panel shape fitted to this page: a wave started on coordinate
    /// axes is drawn on them (PEN-33).
    #[napi]
    pub fn fit_shape_to_page(&self, fit: ShapeFit) -> ShapeFit {
        self.editor().fit_to_page(&fit.into()).into()
    }

    /// Replaces a shape stroke's shape after a handle drag. One undo step.
    #[napi]
    pub fn reshape(&self, id: String, fit: ShapeFit) -> Result<PageChange> {
        let id = core::StrokeId::parse(&id).map_err(invalid)?;
        Ok(self.editor().reshape(&id, &fit.into()).js()?.into())
    }
}
