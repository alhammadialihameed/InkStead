// SPDX-License-Identifier: GPL-3.0-or-later

//! The watercolor brush (PEN-34): how to draw a stroke, the paper tile and
//! the core's reference render. See `inkstead_core::ink::watercolor`.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core as core;

use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::ink::{InkPage, invalid};

/// How to draw one watercolor stroke, in layers: the outline blurred by
/// `bleed_pt` at `bleed_alpha` (under the body, outside it only), the
/// outline filled once at `body_alpha`, the outline stroked
/// `edge_width_pt` wide clipped to itself and blurred by half that at
/// `edge_alpha`, the `stamps` (`x, y, radius, alpha` each: soft pools,
/// full in the middle and clear at the rim), and all of it multiplied by
/// `1 + texture_strength * (t - 0.5) * 2` with `t` the paper tile's value.
#[napi(object)]
pub struct WatercolorPaint {
    pub color: String,
    pub body_alpha: f64,
    pub edge_alpha: f64,
    pub edge_width_pt: f64,
    pub bleed_pt: f64,
    pub bleed_alpha: f64,
    pub texture_strength: f64,
    pub stamps: Vec<f64>,
}

impl From<core::ink::watercolor::Paint> for WatercolorPaint {
    fn from(p: core::ink::watercolor::Paint) -> Self {
        WatercolorPaint {
            color: p.color,
            body_alpha: p.body_alpha,
            edge_alpha: p.edge_alpha,
            edge_width_pt: p.edge_width_pt,
            bleed_pt: p.bleed_pt,
            bleed_alpha: p.bleed_alpha,
            texture_strength: p.texture_strength,
            stamps: p.stamps.into_iter().map(f64::from).collect(),
        }
    }
}

/// The paper tile: 64 × 64 values 0 to 255, row by row; one cell is
/// [`watercolor_tile_cell_pt`] pt on the paper and the tile repeats from
/// the page's corner.
#[napi]
pub fn watercolor_tile() -> Vec<u32> {
    core::ink::watercolor::tile()
        .into_iter()
        .map(u32::from)
        .collect()
}

#[napi]
pub fn watercolor_tile_cell_pt() -> f64 {
    core::ink::watercolor::TILE_CELL_PT
}

/// The wetness steps of the pen's panel: Dry, Medium, Wet.
#[napi]
pub fn watercolor_wetness_steps() -> Vec<f64> {
    core::ink::watercolor::WETNESS_STEPS.to_vec()
}

/// The share of pixels that differ by more than `tolerance` between two
/// RGBA images (the PEN-34 image diff).
#[napi]
pub fn watercolor_image_diff(a: Vec<u32>, b: Vec<u32>, tolerance: u32) -> f64 {
    let bytes = |v: Vec<u32>| v.into_iter().map(|x| x.min(255) as u8).collect::<Vec<u8>>();
    core::ink::watercolor::image_diff(&bytes(a), &bytes(b), tolerance.min(255) as u8)
}

#[napi]
impl InkPage {
    /// How to draw watercolor stroke `id`; `None` for any other stroke.
    #[napi]
    pub fn watercolor_paint(
        &self,
        id: String,
        dark_page: bool,
        e_ink: bool,
    ) -> Result<Option<WatercolorPaint>> {
        let id = core::StrokeId::parse(&id).map_err(invalid)?;
        Ok(self
            .editor()
            .watercolor_paint(&id, core::ink::watercolor::Surface { dark_page, e_ink })
            .map(Into::into))
    }

    /// The core's reference render of watercolor stroke `id` on white
    /// paper: RGBA, `width` × `height` pixels, `scale` pixels per pt, the
    /// top left corner at page point (`x`, `y`).
    #[napi]
    #[allow(clippy::too_many_arguments)]
    pub fn watercolor_reference(
        &self,
        id: String,
        x: f64,
        y: f64,
        width: u32,
        height: u32,
        scale: f64,
        dark_page: bool,
    ) -> Result<Option<Vec<u32>>> {
        let id = core::StrokeId::parse(&id).map_err(invalid)?;
        Ok(self
            .editor()
            .watercolor_reference(
                &id,
                (x, y),
                (width as usize, height as usize),
                scale,
                core::ink::watercolor::Surface {
                    dark_page,
                    e_ink: false,
                },
            )
            .map(|v| v.into_iter().map(u32::from).collect()))
    }
}
