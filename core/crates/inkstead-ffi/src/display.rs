// SPDX-License-Identifier: GPL-3.0-or-later

//! The custom toolbar, eye comfort and e-ink mode (M9). The toolbar
//! layout is stored by the app on its own device; the pen tray position
//! (per device class) and eye comfort are synced settings.

use inkstead_core::display;

use crate::{InkLibrary, InksteadError};

/// Where the pen tray sits (UI-04). Left and right are physical sides and
/// never mirror in right-to-left languages. A floating tray's `x` and `y`
/// are its centre as a fraction (0 to 1) of the canvas width and height.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Enum)]
pub enum ToolbarPosition {
    Top,
    Bottom,
    Left,
    Right,
    Floating { x: f64, y: f64 },
}

/// The kind of device a synced tray position belongs to.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum DeviceClass {
    Tablet,
    Phone,
}

/// The tools on a device's toolbar, in order, and where the tray sits.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ToolbarLayout {
    pub tools: Vec<String>,
    pub position: ToolbarPosition,
}

impl From<display::ToolbarPosition> for ToolbarPosition {
    fn from(p: display::ToolbarPosition) -> Self {
        match p {
            display::ToolbarPosition::Top => ToolbarPosition::Top,
            display::ToolbarPosition::Bottom => ToolbarPosition::Bottom,
            display::ToolbarPosition::Left => ToolbarPosition::Left,
            display::ToolbarPosition::Right => ToolbarPosition::Right,
            display::ToolbarPosition::Floating { x, y } => ToolbarPosition::Floating { x, y },
        }
    }
}

impl ToolbarPosition {
    fn core(self) -> display::ToolbarPosition {
        match self {
            ToolbarPosition::Top => display::ToolbarPosition::Top,
            ToolbarPosition::Bottom => display::ToolbarPosition::Bottom,
            ToolbarPosition::Left => display::ToolbarPosition::Left,
            ToolbarPosition::Right => display::ToolbarPosition::Right,
            // Clamped to the canvas; not-a-number docks at the bottom.
            ToolbarPosition::Floating { x, y } => display::ToolbarPosition::floating(x, y),
        }
    }
}

impl DeviceClass {
    fn core(self) -> display::DeviceClass {
        match self {
            DeviceClass::Tablet => display::DeviceClass::Tablet,
            DeviceClass::Phone => display::DeviceClass::Phone,
        }
    }
}

/// The tools an app has, starts with, and cannot take off.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct ToolbarOffer {
    pub available: Vec<String>,
    pub defaults: Vec<String>,
    pub required: Vec<String>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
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
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct Tint {
    pub red: f64,
    pub green: f64,
    pub blue: f64,
    pub alpha: f64,
}

impl ToolbarOffer {
    fn core(&self) -> display::ToolbarOffer {
        display::ToolbarOffer {
            available: self.available.clone(),
            defaults: self.defaults.clone(),
            required: self.required.clone(),
        }
    }
}

impl From<display::ToolbarLayout> for ToolbarLayout {
    fn from(l: display::ToolbarLayout) -> Self {
        ToolbarLayout {
            tools: l.tools,
            position: l.position.into(),
        }
    }
}

impl ToolbarLayout {
    fn core(&self) -> display::ToolbarLayout {
        display::ToolbarLayout {
            tools: self.tools.clone(),
            position: self.position.core(),
        }
    }
}

impl From<display::EyeComfort> for EyeComfort {
    fn from(c: display::EyeComfort) -> Self {
        EyeComfort {
            on: c.on,
            strength: c.strength,
            scheduled: c.scheduled,
            from_minute: c.from_minute,
            to_minute: c.to_minute,
        }
    }
}

impl EyeComfort {
    fn core(&self) -> display::EyeComfort {
        display::EyeComfort {
            on: self.on,
            strength: self.strength,
            scheduled: self.scheduled,
            from_minute: self.from_minute,
            to_minute: self.to_minute,
        }
    }
}

/// Every tool id a toolbar can hold.
#[uniffi::export]
pub fn toolbar_tools() -> Vec<String> {
    display::TOOLBAR_TOOLS
        .iter()
        .map(|t| (*t).to_owned())
        .collect()
}

/// Reads a stored layout; missing or damaged JSON gives the default.
#[uniffi::export]
pub fn toolbar_layout_parse(json: Option<String>, offer: ToolbarOffer) -> ToolbarLayout {
    offer.core().parse(json.as_deref()).into()
}

/// The layout without unknown or repeated tools, with the required ones.
#[uniffi::export]
pub fn toolbar_layout_clean(layout: ToolbarLayout, offer: ToolbarOffer) -> ToolbarLayout {
    offer.core().clean(layout.core()).into()
}

#[uniffi::export]
pub fn toolbar_layout_default(offer: ToolbarOffer) -> ToolbarLayout {
    offer.core().default_layout().into()
}

/// The JSON to store on this device.
#[uniffi::export]
pub fn toolbar_layout_json(layout: ToolbarLayout) -> String {
    layout.core().to_json()
}

/// The layout with the tool at `from` moved to `to`.
#[uniffi::export]
pub fn toolbar_layout_move(layout: ToolbarLayout, from: u32, to: u32) -> ToolbarLayout {
    layout.core().moved(from as usize, to as usize).into()
}

/// Where a dragged pen tray lands when let go at `drop_x`, `drop_y`: docked
/// to the nearest canvas edge within `snap_distance`, otherwise floating
/// with the whole tray on the canvas. All values are canvas points (dp on
/// Android) from the top-left corner; the app animates the move.
#[uniffi::export]
pub fn toolbar_snap(
    drop_x: f64,
    drop_y: f64,
    canvas_width: f64,
    canvas_height: f64,
    tray_width: f64,
    tray_height: f64,
    snap_distance: f64,
) -> ToolbarPosition {
    display::snap_toolbar(
        drop_x,
        drop_y,
        canvas_width,
        canvas_height,
        tray_width,
        tray_height,
        snap_distance,
    )
    .into()
}

/// The distance in points (dp) within which a dropped tray docks, 48.
#[uniffi::export]
pub fn toolbar_snap_distance() -> f64 {
    display::TOOLBAR_SNAP_DISTANCE
}

/// Reads the synced value; missing or damaged JSON gives the default (off).
#[uniffi::export]
pub fn eye_comfort_parse(json: Option<String>) -> EyeComfort {
    display::EyeComfort::parse(json.as_deref()).into()
}

/// The JSON for the synced setting [`eye_comfort_key`].
#[uniffi::export]
pub fn eye_comfort_json(comfort: EyeComfort) -> String {
    comfort.core().to_json()
}

/// The synced setting key, `eyeComfort`.
#[uniffi::export]
pub fn eye_comfort_key() -> String {
    display::EYE_COMFORT_KEY.to_owned()
}

/// The overlay at `minute` after midnight (fully clear when off).
#[uniffi::export]
pub fn eye_comfort_tint(comfort: EyeComfort, minute: u32) -> Tint {
    let t = comfort.core().tint_at(minute);
    Tint {
        red: t.red,
        green: t.green,
        blue: t.blue,
        alpha: t.alpha,
    }
}

/// Minutes until the schedule starts or ends, or `None`.
#[uniffi::export]
pub fn eye_comfort_minutes_to_change(comfort: EyeComfort, minute: u32) -> Option<u32> {
    comfort.core().minutes_to_change(minute)
}

/// Whether these build names belong to a known e-ink device.
#[uniffi::export]
pub fn looks_like_eink(manufacturer: String, brand: String, model: String, device: String) -> bool {
    display::looks_like_eink(&manufacturer, &brand, &model, &device)
}

#[uniffi::export]
impl InkLibrary {
    /// The synced eye comfort choices; off until set.
    pub fn eye_comfort(&self) -> Result<EyeComfort, InksteadError> {
        Ok(self.inner.eye_comfort()?.into())
    }

    pub fn set_eye_comfort(&self, comfort: EyeComfort) -> Result<(), InksteadError> {
        Ok(self.inner.set_eye_comfort(&comfort.core())?)
    }

    /// Where the pen tray sits on this class of device, from the synced
    /// settings; `None` until it was moved on a device of this class (show
    /// the bottom dock, or carry over the layout's own position).
    pub fn toolbar_position(
        &self,
        device_class: DeviceClass,
    ) -> Result<Option<ToolbarPosition>, InksteadError> {
        Ok(self
            .inner
            .toolbar_position(device_class.core())?
            .map(Into::into))
    }

    /// Stores where the pen tray sits for every device of this class.
    pub fn set_toolbar_position(
        &self,
        device_class: DeviceClass,
        position: ToolbarPosition,
    ) -> Result<(), InksteadError> {
        Ok(self
            .inner
            .set_toolbar_position(device_class.core(), position.core())?)
    }
}

// The pressure curve (PEN-03), a setting of this device. Stored as the
// core's short string: `light`, `default`, `firm` or `custom:x1,y1,x2,y2`.

/// The settings key the apps store the curve under, `pen.pressureCurve`.
#[uniffi::export]
pub fn pressure_curve_key() -> String {
    inkstead_core::PRESSURE_CURVE_KEY.to_owned()
}

/// The stored value cleaned up: unknown values become `default`.
#[uniffi::export]
pub fn pressure_curve_normalize(curve: Option<String>) -> String {
    inkstead_core::PressureCurve::parse(curve.as_deref()).to_stored()
}

/// `light`, `default`, `firm` or `custom`: which card is chosen.
#[uniffi::export]
pub fn pressure_curve_name(curve: Option<String>) -> String {
    inkstead_core::PressureCurve::parse(curve.as_deref())
        .name()
        .to_owned()
}

/// The pressure to hand the core for a measured pressure in 0..1. Negative
/// or NaN (no pressure) comes back unchanged.
#[uniffi::export]
pub fn pressure_curve_apply(curve: Option<String>, pressure: f32) -> f32 {
    if !(pressure.is_finite() && pressure >= 0.0) {
        return pressure;
    }
    inkstead_core::PressureCurve::parse(curve.as_deref()).apply(f64::from(pressure)) as f32
}

/// `n` points along the curve as x, y pairs from 0 to 1, to draw it.
#[uniffi::export]
pub fn pressure_curve_samples(curve: Option<String>, n: u32) -> Vec<f32> {
    inkstead_core::PressureCurve::parse(curve.as_deref())
        .samples(n.min(1024) as usize)
        .into_iter()
        .flat_map(|(x, y)| [x as f32, y as f32])
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn offer() -> ToolbarOffer {
        ToolbarOffer {
            available: vec![],
            defaults: vec!["ballpoint".into(), "eraser".into()],
            required: vec!["more".into()],
        }
    }

    #[test]
    fn toolbar_layout_round_trips() {
        let layout = toolbar_layout_default(offer());
        assert_eq!(layout.tools, ["ballpoint", "eraser", "more"]);
        assert_eq!(layout.position, ToolbarPosition::Bottom);
        let moved = toolbar_layout_move(
            ToolbarLayout {
                position: ToolbarPosition::Floating { x: 0.2, y: 0.6 },
                ..layout
            },
            0,
            1,
        );
        let back = toolbar_layout_parse(Some(toolbar_layout_json(moved.clone())), offer());
        assert_eq!(back, moved);
        assert_eq!(back.tools, ["eraser", "ballpoint", "more"]);
        assert!(toolbar_tools().contains(&"lasso".to_owned()));
        // A layout stored by an app before the pen tray.
        let old = r#"{"v":1,"tools":["eraser"],"position":"floating"}"#;
        assert_eq!(
            toolbar_layout_parse(Some(old.into()), offer()).position,
            ToolbarPosition::Bottom
        );
        // A place off the canvas is pulled back onto it.
        let off = toolbar_layout_clean(
            ToolbarLayout {
                tools: vec!["eraser".into()],
                position: ToolbarPosition::Floating {
                    x: 3.0,
                    y: f64::NAN,
                },
            },
            offer(),
        );
        assert_eq!(off.position, ToolbarPosition::Bottom);
    }

    #[test]
    fn the_tray_snaps_and_its_position_syncs_per_device_class() {
        let d = toolbar_snap_distance();
        assert_eq!(d, 48.0);
        assert_eq!(
            toolbar_snap(500.0, 20.0, 1000.0, 800.0, 300.0, 60.0, d),
            ToolbarPosition::Top
        );
        assert_eq!(
            toolbar_snap(500.0, 400.0, 1000.0, 800.0, 300.0, 60.0, d),
            ToolbarPosition::Floating { x: 0.5, y: 0.5 }
        );
        let dir = tempfile::tempdir().unwrap();
        let lib = crate::open_library(dir.path().to_string_lossy().into_owned()).unwrap();
        assert_eq!(lib.toolbar_position(DeviceClass::Phone).unwrap(), None);
        lib.set_toolbar_position(DeviceClass::Phone, ToolbarPosition::Left)
            .unwrap();
        assert_eq!(
            lib.toolbar_position(DeviceClass::Phone).unwrap(),
            Some(ToolbarPosition::Left)
        );
        assert_eq!(lib.toolbar_position(DeviceClass::Tablet).unwrap(), None);
    }

    #[test]
    fn eye_comfort_tint_follows_the_schedule() {
        let comfort = EyeComfort {
            on: true,
            strength: 1.0,
            scheduled: true,
            from_minute: 1200,
            to_minute: 360,
        };
        assert_eq!(eye_comfort_tint(comfort.clone(), 720).alpha, 0.0);
        assert!(eye_comfort_tint(comfort.clone(), 1300).alpha > 0.0);
        assert_eq!(
            eye_comfort_minutes_to_change(comfort.clone(), 1190),
            Some(10)
        );
        assert_eq!(
            eye_comfort_parse(Some(eye_comfort_json(comfort.clone()))),
            comfort
        );
        assert!(!eye_comfort_parse(None).on);
        assert_eq!(eye_comfort_key(), "eyeComfort");
        assert!(looks_like_eink(
            "Onyx".into(),
            "BOOX".into(),
            "Go".into(),
            "go".into()
        ));
    }
    #[test]
    fn pressure_curve_follows_the_choice() {
        assert_eq!(pressure_curve_key(), "pen.pressureCurve");
        assert_eq!(pressure_curve_normalize(Some("soft".into())), "light");
        assert_eq!(pressure_curve_normalize(None), "default");
        assert_eq!(
            pressure_curve_name(Some("custom:0,0.6,0.4,1".into())),
            "custom"
        );
        assert!((pressure_curve_apply(Some("firm".into()), 0.5) - 0.25).abs() < 1e-6);
        assert!((pressure_curve_apply(Some("light".into()), 0.25) - 0.5).abs() < 1e-6);
        assert_eq!(pressure_curve_apply(Some("light".into()), -1.0), -1.0);
        assert!(pressure_curve_apply(Some("firm".into()), f32::NAN).is_nan());
        assert_eq!(
            pressure_curve_samples(Some("firm".into()), 3),
            vec![0.0, 0.0, 0.5, 0.25, 1.0, 1.0]
        );
    }
}
