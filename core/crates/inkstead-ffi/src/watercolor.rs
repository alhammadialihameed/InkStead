// SPDX-License-Identifier: GPL-3.0-or-later

//! The watercolor brush (PEN-34): how to draw a stroke, the paper tile and
//! the core's reference render. See `inkstead_core::ink::watercolor`.

use inkstead_core as core;

use crate::InksteadError;
use crate::ink::{InkPage, invalid};

/// How to draw one watercolor stroke, in layers: the outline blurred by
/// `bleed_pt` at `bleed_alpha` (under the body, outside it only), the
/// outline filled once at `body_alpha`, the outline stroked
/// `edge_width_pt` wide clipped to itself and blurred by half that at
/// `edge_alpha`, the `stamps` (`x, y, radius, alpha` each: soft pools,
/// full in the middle and clear at the rim), and all of it multiplied by
/// `1 + texture_strength * (t - 0.5) * 2` with `t` the paper tile's value.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct WatercolorPaint {
    pub color: String,
    pub body_alpha: f32,
    pub edge_alpha: f32,
    pub edge_width_pt: f32,
    pub bleed_pt: f32,
    pub bleed_alpha: f32,
    pub texture_strength: f32,
    pub stamps: Vec<f32>,
}

impl From<core::ink::watercolor::Paint> for WatercolorPaint {
    fn from(p: core::ink::watercolor::Paint) -> Self {
        WatercolorPaint {
            color: p.color,
            body_alpha: p.body_alpha as f32,
            edge_alpha: p.edge_alpha as f32,
            edge_width_pt: p.edge_width_pt as f32,
            bleed_pt: p.bleed_pt as f32,
            bleed_alpha: p.bleed_alpha as f32,
            texture_strength: p.texture_strength as f32,
            stamps: p.stamps,
        }
    }
}

/// The paper tile: 64 × 64 values 0 to 255, row by row; one cell is
/// [`watercolor_tile_cell_pt`] pt on the paper and the tile repeats from
/// the page's corner.
#[uniffi::export]
pub fn watercolor_tile() -> Vec<u8> {
    core::ink::watercolor::tile()
}

#[uniffi::export]
pub fn watercolor_tile_cell_pt() -> f32 {
    core::ink::watercolor::TILE_CELL_PT as f32
}

/// The wetness steps of the pen's panel: Dry, Medium, Wet.
#[uniffi::export]
pub fn watercolor_wetness_steps() -> Vec<f32> {
    core::ink::watercolor::WETNESS_STEPS
        .iter()
        .map(|w| *w as f32)
        .collect()
}

/// The share of pixels that differ by more than `tolerance` between two
/// RGBA images (the PEN-34 image diff).
#[uniffi::export]
pub fn watercolor_image_diff(a: Vec<u8>, b: Vec<u8>, tolerance: u8) -> f32 {
    core::ink::watercolor::image_diff(&a, &b, tolerance) as f32
}

#[uniffi::export]
impl InkPage {
    /// How to draw watercolor stroke `id`; `None` for any other stroke.
    pub fn watercolor_paint(
        &self,
        id: String,
        dark_page: bool,
        e_ink: bool,
    ) -> Result<Option<WatercolorPaint>, InksteadError> {
        let id = core::StrokeId::parse(&id).map_err(invalid)?;
        Ok(self
            .editor()
            .watercolor_paint(&id, core::ink::watercolor::Surface { dark_page, e_ink })
            .map(Into::into))
    }

    /// The core's reference render of watercolor stroke `id` on white
    /// paper: RGBA, `width` × `height` pixels, `scale` pixels per pt, the
    /// top left corner at page point (`x`, `y`).
    #[allow(clippy::too_many_arguments)]
    pub fn watercolor_reference(
        &self,
        id: String,
        x: f32,
        y: f32,
        width: u32,
        height: u32,
        scale: f32,
        dark_page: bool,
    ) -> Result<Option<Vec<u8>>, InksteadError> {
        let id = core::StrokeId::parse(&id).map_err(invalid)?;
        Ok(self.editor().watercolor_reference(
            &id,
            (f64::from(x), f64::from(y)),
            (width as usize, height as usize),
            f64::from(scale),
            core::ink::watercolor::Surface {
                dark_page,
                e_ink: false,
            },
        ))
    }
}
