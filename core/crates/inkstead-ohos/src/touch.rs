// SPDX-License-Identifier: GPL-3.0-or-later

//! The touch model (ADR 0001) for ArkTS: the app reports every touch on a
//! page and the core says what it is, the same rules as on the iPad and
//! Android. Enums travel as the strings below; positions and radius in pt
//! (vp), time in ms on the app's clock.

use std::sync::{Arc, Mutex};

use inkstead_core::touch as ct;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::ink::{invalid, lock};

/// The settings the rules read; a change applies at once.
#[napi(object)]
pub struct TouchRules {
    /// One finger draws instead of scrolling.
    pub finger_drawing: bool,
    /// Touches with a contact radius from this size (pt) are a palm.
    pub palm_radius_pt: f64,
    /// A tap with two fingers undoes.
    pub undo_tap: bool,
    /// A tap with three fingers redoes.
    pub redo_tap: bool,
    /// Read mode: nothing draws, the pen scrolls like a finger.
    pub read_mode: bool,
    /// Hold to shape: `off`, `short` (0.5 s) or `long` (1 s).
    pub hold_to_shape: String,
    /// The hand that holds the pen: `left` or `right`; left out or empty
    /// while the person has not said. A finger on its side of the pen is
    /// that hand's palm.
    pub writing_hand: Option<String>,
}

/// The smallest and largest zoom of a page.
#[napi(object)]
pub struct TouchZoomLimits {
    pub min: f64,
    pub max: f64,
}

fn pointer(p: &str) -> Result<ct::Pointer> {
    match p {
        "pen" => Ok(ct::Pointer::Pen),
        "finger" => Ok(ct::Pointer::Finger),
        "mouse" => Ok(ct::Pointer::Mouse),
        other => Err(invalid(format!("unknown pointer {other}"))),
    }
}

fn phase(p: &str) -> Result<ct::Phase> {
    match p {
        "down" => Ok(ct::Phase::Down),
        "move" => Ok(ct::Phase::Move),
        "up" => Ok(ct::Phase::Up),
        "cancel" => Ok(ct::Phase::Cancel),
        other => Err(invalid(format!("unknown phase {other}"))),
    }
}

fn hold(h: &str) -> ct::HoldToShape {
    match h {
        "off" => ct::HoldToShape::Off,
        "long" => ct::HoldToShape::Long,
        _ => ct::HoldToShape::Short,
    }
}

fn meaning(m: ct::Meaning) -> String {
    match m {
        ct::Meaning::DrawingStroke => "drawingStroke",
        ct::Meaning::Scroll => "scroll",
        ct::Meaning::Palm => "palm",
        ct::Meaning::HeldFinger => "heldFinger",
        ct::Meaning::ObjectTap => "objectTap",
        ct::Meaning::LongPress => "longPress",
    }
    .to_owned()
}

fn tap_action(a: ct::TapAction) -> String {
    match a {
        ct::TapAction::Undo => "undo",
        ct::TapAction::Redo => "redo",
        ct::TapAction::SwitchZoom => "switchZoom",
        ct::TapAction::FitEverything => "fitEverything",
        ct::TapAction::Nothing => "nothing",
    }
    .to_owned()
}

/// Touches with at least this contact radius (pt) are a palm, for a palm
/// size `small`, `medium` or `large`.
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn palm_radius_pt(size: String) -> f64 {
    match size.as_str() {
        "small" => ct::PalmSize::Small,
        "large" => ct::PalmSize::Large,
        _ => ct::PalmSize::Medium,
    }
    .radius_pt()
}

/// Follows the touches of one page.
#[napi]
pub struct TouchModel {
    inner: Arc<Mutex<ct::TouchModel>>,
}

#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn new_touch_model() -> TouchModel {
    TouchModel {
        inner: Arc::new(Mutex::new(ct::TouchModel::new())),
    }
}

#[napi]
impl TouchModel {
    #[napi]
    pub fn set_rules(&self, rules: TouchRules) {
        lock(&self.inner).set_settings(ct::TouchSettings {
            finger_drawing: rules.finger_drawing,
            palm_radius_pt: rules.palm_radius_pt,
            undo_tap: rules.undo_tap,
            redo_tap: rules.redo_tap,
            read_mode: rules.read_mode,
            hold_to_shape: hold(&rules.hold_to_shape),
            writing_hand: match rules.writing_hand.as_deref() {
                Some("left") => Some(ct::Hand::Left),
                Some("right") => Some(ct::Hand::Right),
                _ => None,
            },
        });
    }

    #[napi]
    pub fn set_whiteboard(&self, whiteboard: bool) {
        lock(&self.inner).set_whiteboard(whiteboard);
    }

    /// Reports one touch and answers what it is: `drawingStroke`, `scroll`,
    /// `palm`, `heldFinger`, `objectTap` or `longPress`. `pointer` is `pen`,
    /// `finger` or `mouse`; `phase` `down`, `move`, `up` or `cancel`.
    #[napi]
    #[allow(clippy::too_many_arguments)]
    pub fn touch(
        &self,
        id: i64,
        pointer_kind: String,
        touch_phase: String,
        x: f64,
        y: f64,
        radius: Option<f64>,
        t_ms: f64,
        on_object: bool,
    ) -> Result<String> {
        let touch = ct::Touch {
            id: id as u64,
            pointer: pointer(&pointer_kind)?,
            phase: phase(&touch_phase)?,
            at: (x, y),
            radius,
            t_ms,
            on_object,
        };
        Ok(meaning(lock(&self.inner).touch(touch)))
    }

    /// What a tap with `fingers` fingers, `taps` times does: `undo`, `redo`,
    /// `switchZoom`, `fitEverything` or `nothing`.
    #[napi]
    pub fn tap(&self, fingers: u32, taps: u32, start_ms: f64, end_ms: f64) -> String {
        tap_action(lock(&self.inner).tap(fingers, taps, start_ms, end_ms))
    }

    /// 50 % to 400 % of `page_width` in a notebook, 10 % to 800 % on a
    /// whiteboard; in the horizontal page flow down to `whole_page`.
    #[napi]
    pub fn zoom_limits(&self, page_width: f64, whole_page: Option<f64>) -> TouchZoomLimits {
        let (min, max) = lock(&self.inner).zoom_limits(page_width, whole_page);
        TouchZoomLimits { min, max }
    }

    /// The zoom a double tap goes to from `current`.
    #[napi]
    pub fn switch_zoom(&self, current: f64, page_width: f64) -> f64 {
        lock(&self.inner).switch_zoom(current, page_width)
    }

    #[napi]
    pub fn double_tap_fingers(&self) -> u32 {
        lock(&self.inner).double_tap_fingers()
    }

    #[napi]
    pub fn would_draw(&self, pointer_kind: String, radius: Option<f64>, t_ms: f64) -> Result<bool> {
        Ok(lock(&self.inner).would_draw(pointer(&pointer_kind)?, radius, t_ms))
    }

    #[napi]
    pub fn is_palm_sized(&self, radius: f64) -> bool {
        lock(&self.inner).is_palm_sized(radius)
    }

    /// `[x, y]` where the held finger landed; empty when there is none.
    #[napi]
    pub fn held_finger(&self) -> Vec<f64> {
        lock(&self.inner)
            .held_finger()
            .map(|p| vec![p.0, p.1])
            .unwrap_or_default()
    }

    /// Ms until the drawing stroke has rested long enough to become a
    /// shape; zero when it has, below zero when nothing can.
    #[napi]
    pub fn shape_hold_in(&self, now_ms: f64) -> f64 {
        lock(&self.inner).shape_hold_in(now_ms).unwrap_or(-1.0)
    }

    #[napi]
    pub fn long_press(&self, now_ms: f64) -> bool {
        lock(&self.inner).long_press(now_ms)
    }

    #[napi]
    pub fn scroll_blocked(&self, now_ms: f64) -> bool {
        lock(&self.inner).scroll_blocked(now_ms)
    }

    #[napi]
    pub fn reset(&self) {
        lock(&self.inner).reset();
    }

    /// The held finger lets go without lifting (a tap on its chip): it
    /// counts as a palm until it lifts. True when there was one.
    #[napi]
    pub fn let_go_held_finger(&self, t_ms: f64) -> bool {
        lock(&self.inner).let_go_held_finger(t_ms)
    }

    /// The ids of the touches that are down, to check against the touches
    /// the app still has.
    #[napi]
    pub fn down_ids(&self) -> Vec<f64> {
        lock(&self.inner)
            .down_ids()
            .into_iter()
            .map(|id| id as f64)
            .collect()
    }

    /// Debug builds: saves every gesture to a JSON file in `dir`
    /// (`docs/perf/touch-recordings.md`); `undefined` stops.
    #[napi]
    pub fn record_to(&self, dir: Option<String>) {
        lock(&self.inner).record_to(dir.map(std::path::PathBuf::from));
    }
}
