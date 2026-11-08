// SPDX-License-Identifier: GPL-3.0-or-later

//! The custom toolbar, eye comfort and e-ink mode (M9), the same calls as
//! the UniFFI bindings.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use inkstead_core::display;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

/// `position`: `top`, `left`, `right` or `floating`.
#[napi(object)]
pub struct ToolbarLayout {
    pub tools: Vec<String>,
    pub position: String,
}

#[napi(object)]
pub struct ToolbarOffer {
    pub available: Vec<String>,
    pub defaults: Vec<String>,
    pub required: Vec<String>,
}

#[napi(object)]
pub struct EyeComfort {
    pub on: bool,
    /// 0 to 1.
    pub strength: f64,
    pub scheduled: bool,
    /// Minutes after midnight, local time.
    pub from_minute: u32,
    pub to_minute: u32,
}

/// An overlay color, each part 0 to 1.
#[napi(object)]
pub struct Tint {
    pub red: f64,
    pub green: f64,
    pub blue: f64,
    pub alpha: f64,
}

fn offer(o: ToolbarOffer) -> display::ToolbarOffer {
    display::ToolbarOffer {
        available: o.available,
        defaults: o.defaults,
        required: o.required,
    }
}

fn layout(l: ToolbarLayout) -> display::ToolbarLayout {
    display::ToolbarLayout {
        tools: l.tools,
        position: display::ToolbarPosition::parse(&l.position),
    }
}

fn to_js(l: display::ToolbarLayout) -> ToolbarLayout {
    ToolbarLayout {
        tools: l.tools,
        position: l.position.as_str().to_owned(),
    }
}

fn comfort(c: EyeComfort) -> display::EyeComfort {
    display::EyeComfort {
        on: c.on,
        strength: c.strength,
        scheduled: c.scheduled,
        from_minute: c.from_minute,
        to_minute: c.to_minute,
    }
}

#[napi]
pub fn toolbar_tools() -> Vec<String> {
    display::TOOLBAR_TOOLS
        .iter()
        .map(|t| (*t).to_owned())
        .collect()
}

#[napi]
pub fn toolbar_layout_parse(json: Option<String>, o: ToolbarOffer) -> ToolbarLayout {
    to_js(offer(o).parse(json.as_deref()))
}

#[napi]
pub fn toolbar_layout_clean(l: ToolbarLayout, o: ToolbarOffer) -> ToolbarLayout {
    to_js(offer(o).clean(layout(l)))
}

#[napi]
pub fn toolbar_layout_default(o: ToolbarOffer) -> ToolbarLayout {
    to_js(offer(o).default_layout())
}

#[napi]
pub fn toolbar_layout_json(l: ToolbarLayout) -> String {
    layout(l).to_json()
}

#[napi]
pub fn toolbar_layout_move(l: ToolbarLayout, from: u32, to: u32) -> ToolbarLayout {
    to_js(layout(l).moved(from as usize, to as usize))
}

fn to_js_comfort(c: display::EyeComfort) -> EyeComfort {
    EyeComfort {
        on: c.on,
        strength: c.strength,
        scheduled: c.scheduled,
        from_minute: c.from_minute,
        to_minute: c.to_minute,
    }
}

#[napi]
pub fn eye_comfort_parse(json: Option<String>) -> EyeComfort {
    to_js_comfort(display::EyeComfort::parse(json.as_deref()))
}

#[napi]
pub fn eye_comfort_json(c: EyeComfort) -> String {
    comfort(c).to_json()
}

#[napi]
pub fn eye_comfort_key() -> String {
    display::EYE_COMFORT_KEY.to_owned()
}

#[napi]
pub fn eye_comfort_tint(c: EyeComfort, minute: u32) -> Tint {
    let t = comfort(c).tint_at(minute);
    Tint {
        red: t.red,
        green: t.green,
        blue: t.blue,
        alpha: t.alpha,
    }
}

#[napi]
pub fn eye_comfort_minutes_to_change(c: EyeComfort, minute: u32) -> Option<u32> {
    comfort(c).minutes_to_change(minute)
}

#[napi]
pub fn looks_like_eink(manufacturer: String, brand: String, model: String, device: String) -> bool {
    display::looks_like_eink(&manufacturer, &brand, &model, &device)
}

#[napi]
impl InkLibrary {
    /// The synced eye comfort choices; off until set.
    #[napi]
    pub fn eye_comfort(&self) -> Result<EyeComfort> {
        Ok(to_js_comfort(
            self.inner.eye_comfort().map_err(to_js_error)?,
        ))
    }

    #[napi]
    pub fn set_eye_comfort(&self, c: EyeComfort) -> Result<()> {
        self.inner.set_eye_comfort(&comfort(c)).map_err(to_js_error)
    }
}

// The pressure curve (PEN-03), a setting of this device. Stored as the
// core's short string: `light`, `default`, `firm` or `custom:x1,y1,x2,y2`.

/// The settings key the apps store the curve under, `pen.pressureCurve`.
#[napi]
pub fn pressure_curve_key() -> String {
    inkstead_core::PRESSURE_CURVE_KEY.to_owned()
}

/// The stored value cleaned up: unknown values become `default`.
#[napi]
pub fn pressure_curve_normalize(curve: Option<String>) -> String {
    inkstead_core::PressureCurve::parse(curve.as_deref()).to_stored()
}

/// `light`, `default`, `firm` or `custom`: which card is chosen.
#[napi]
pub fn pressure_curve_name(curve: Option<String>) -> String {
    inkstead_core::PressureCurve::parse(curve.as_deref())
        .name()
        .to_owned()
}

/// The pressure to hand the core for a measured pressure in 0..1. Negative
/// or NaN (no pressure) comes back unchanged.
#[napi]
pub fn pressure_curve_apply(curve: Option<String>, pressure: f64) -> f64 {
    if !(pressure.is_finite() && pressure >= 0.0) {
        return pressure;
    }
    inkstead_core::PressureCurve::parse(curve.as_deref()).apply(pressure)
}

/// `n` points along the curve as x, y pairs from 0 to 1, to draw it.
#[napi]
pub fn pressure_curve_samples(curve: Option<String>, n: u32) -> Vec<f64> {
    inkstead_core::PressureCurve::parse(curve.as_deref())
        .samples(n.min(1024) as usize)
        .into_iter()
        .flat_map(|(x, y)| [x, y])
        .collect()
}
