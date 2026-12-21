// SPDX-License-Identifier: GPL-3.0-or-later

//! The touch model (ADR 0001): the app reports every touch on a page and
//! the core says what it is.

use std::sync::{Arc, Mutex};

use inkstead_core::touch as ct;

use crate::ink::lock;

/// What touched the page.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TouchPointer {
    Pen,
    Finger,
    Mouse,
}

/// Where a touch is in its life.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TouchPhase {
    Down,
    Move,
    Up,
    /// The system took the touch away.
    Cancel,
}

/// What a touch is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TouchMeaning {
    DrawingStroke,
    Scroll,
    /// Ignored.
    Palm,
    /// Changes the pen's stroke; it never scrolls or zooms.
    HeldFinger,
    /// A tap on an object: the app acts on the object. Said when the touch
    /// lifts.
    ObjectTap,
    /// A finger that rested still; it never scrolls, draws or taps.
    LongPress,
}

/// The settings the rules read; a change applies at once.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct TouchRules {
    /// One finger draws instead of scrolling.
    pub finger_drawing: bool,
    /// Touches with a contact radius from this size (pt) are a palm.
    pub palm_radius_pt: f32,
    /// A tap with two fingers undoes.
    pub undo_tap: bool,
    /// A tap with three fingers redoes.
    pub redo_tap: bool,
    /// Read mode: nothing draws, the pen scrolls like a finger.
    pub read_mode: bool,
    /// Hold to shape: how long a drawing stroke rests before it becomes a
    /// shape.
    pub hold_to_shape: TouchHoldToShape,
    /// The hand that holds the pen, when the person said: a finger on its
    /// side of the pen is that hand's palm. `None` leaves the side out.
    #[uniffi(default = None)]
    pub writing_hand: Option<TouchHand>,
}

/// The hand that holds the pen (UI-06).
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TouchHand {
    Left,
    Right,
}

/// Hold to shape (PEN-18).
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TouchHoldToShape {
    Off,
    /// Half a second.
    Short,
    /// A second.
    Long,
}

/// The smallest and largest zoom of a page.
#[derive(Clone, Copy, Debug, PartialEq, uniffi::Record)]
pub struct TouchZoomLimits {
    pub min: f64,
    pub max: f64,
}

/// What a tap with fingers does.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TouchTapAction {
    Undo,
    Redo,
    /// A double tap in a notebook: page width, or back to the previous zoom.
    SwitchZoom,
    /// A double tap on a whiteboard: fit everything.
    FitEverything,
    Nothing,
}

impl From<ct::TapAction> for TouchTapAction {
    fn from(a: ct::TapAction) -> Self {
        match a {
            ct::TapAction::Undo => TouchTapAction::Undo,
            ct::TapAction::Redo => TouchTapAction::Redo,
            ct::TapAction::SwitchZoom => TouchTapAction::SwitchZoom,
            ct::TapAction::FitEverything => TouchTapAction::FitEverything,
            ct::TapAction::Nothing => TouchTapAction::Nothing,
        }
    }
}

/// The palm size setting, per device.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
pub enum TouchPalmSize {
    Small,
    Medium,
    Large,
}

/// Touches with at least this contact radius (pt) are a palm, for a palm
/// size. Hand it to the touch model in `TouchRules.palm_radius_pt`.
#[uniffi::export]
pub fn palm_radius_pt(size: TouchPalmSize) -> f32 {
    let size = match size {
        TouchPalmSize::Small => ct::PalmSize::Small,
        TouchPalmSize::Medium => ct::PalmSize::Medium,
        TouchPalmSize::Large => ct::PalmSize::Large,
    };
    size.radius_pt() as f32
}

impl From<TouchPointer> for ct::Pointer {
    fn from(p: TouchPointer) -> Self {
        match p {
            TouchPointer::Pen => ct::Pointer::Pen,
            TouchPointer::Finger => ct::Pointer::Finger,
            TouchPointer::Mouse => ct::Pointer::Mouse,
        }
    }
}

impl From<TouchPhase> for ct::Phase {
    fn from(p: TouchPhase) -> Self {
        match p {
            TouchPhase::Down => ct::Phase::Down,
            TouchPhase::Move => ct::Phase::Move,
            TouchPhase::Up => ct::Phase::Up,
            TouchPhase::Cancel => ct::Phase::Cancel,
        }
    }
}

impl From<ct::Meaning> for TouchMeaning {
    fn from(m: ct::Meaning) -> Self {
        match m {
            ct::Meaning::DrawingStroke => TouchMeaning::DrawingStroke,
            ct::Meaning::Scroll => TouchMeaning::Scroll,
            ct::Meaning::Palm => TouchMeaning::Palm,
            ct::Meaning::HeldFinger => TouchMeaning::HeldFinger,
            ct::Meaning::ObjectTap => TouchMeaning::ObjectTap,
            ct::Meaning::LongPress => TouchMeaning::LongPress,
        }
    }
}

/// Follows the touches of one page. Positions and radius in pt, time in
/// ms on the app's clock (the same clock for `touch` and
/// `scroll_blocked`).
#[derive(uniffi::Object)]
pub struct TouchModel {
    inner: Mutex<ct::TouchModel>,
}

#[uniffi::export]
impl TouchModel {
    #[uniffi::constructor]
    pub fn new() -> Arc<Self> {
        Arc::new(TouchModel {
            inner: Mutex::new(ct::TouchModel::new()),
        })
    }

    pub fn set_rules(&self, rules: TouchRules) {
        let mut model = lock(&self.inner);
        model.set_settings(ct::TouchSettings {
            finger_drawing: rules.finger_drawing,
            palm_radius_pt: f64::from(rules.palm_radius_pt),
            undo_tap: rules.undo_tap,
            redo_tap: rules.redo_tap,
            read_mode: rules.read_mode,
            hold_to_shape: match rules.hold_to_shape {
                TouchHoldToShape::Off => ct::HoldToShape::Off,
                TouchHoldToShape::Short => ct::HoldToShape::Short,
                TouchHoldToShape::Long => ct::HoldToShape::Long,
            },
        });
        model.set_writing_hand(rules.writing_hand.map(|h| match h {
            TouchHand::Left => ct::Hand::Left,
            TouchHand::Right => ct::Hand::Right,
        }));
    }

    pub fn set_whiteboard(&self, whiteboard: bool) {
        lock(&self.inner).set_whiteboard(whiteboard);
    }

    /// What a tap with `fingers` fingers, `taps` times, from its first
    /// touch at `start_ms` to its end at `end_ms` does.
    pub fn tap(&self, fingers: u32, taps: u32, start_ms: f64, end_ms: f64) -> TouchTapAction {
        lock(&self.inner)
            .tap(fingers, taps, start_ms, end_ms)
            .into()
    }

    /// The zoom limits: 50 % to 400 % of `page_width` in a notebook, 10 %
    /// to 800 % on a whiteboard; in the horizontal page flow down to
    /// `whole_page`, where the whole page fits.
    pub fn zoom_limits(&self, page_width: f64, whole_page: Option<f64>) -> TouchZoomLimits {
        let (min, max) = lock(&self.inner).zoom_limits(page_width, whole_page);
        TouchZoomLimits { min, max }
    }

    /// Whether a touch that lands now would draw a stroke; asking changes
    /// nothing.
    pub fn would_draw(&self, pointer: TouchPointer, radius: Option<f32>, t_ms: f64) -> bool {
        lock(&self.inner).would_draw(pointer.into(), radius.map(f64::from), t_ms)
    }

    /// Whether a contact of this radius (pt) is a palm by its size alone.
    pub fn is_palm_sized(&self, radius: f32) -> bool {
        lock(&self.inner).is_palm_sized(f64::from(radius))
    }

    /// How many fingers a double tap takes.
    pub fn double_tap_fingers(&self) -> u32 {
        lock(&self.inner).double_tap_fingers()
    }

    /// The zoom a double tap goes to from `current`: page width, or back to
    /// the previous zoom.
    pub fn switch_zoom(&self, current: f64, page_width: f64) -> f64 {
        lock(&self.inner).switch_zoom(current, page_width)
    }

    /// Reports one touch and answers what it is. `radius` is the contact
    /// radius when the platform reports one; `on_object` says whether an
    /// object is under the touch (read on `Down`).
    #[allow(clippy::too_many_arguments)]
    pub fn touch(
        &self,
        id: u64,
        pointer: TouchPointer,
        phase: TouchPhase,
        x: f32,
        y: f32,
        radius: Option<f32>,
        t_ms: f64,
        on_object: bool,
    ) -> TouchMeaning {
        lock(&self.inner)
            .touch(ct::Touch {
                id,
                pointer: pointer.into(),
                phase: phase.into(),
                at: (f64::from(x), f64::from(y)),
                radius: radius.map(f64::from),
                t_ms,
                on_object,
            })
            .into()
    }

    /// Where the held finger landed (`[x, y]`), for the chip; empty when
    /// there is none.
    pub fn held_finger(&self) -> Vec<f32> {
        lock(&self.inner)
            .held_finger()
            .map(|p| vec![p.0 as f32, p.1 as f32])
            .unwrap_or_default()
    }

    /// How long (ms) from `now_ms` until the drawing stroke has rested long
    /// enough to become a shape; zero when it has, below zero when nothing
    /// can (off, or no drawing stroke down).
    pub fn shape_hold_in(&self, now_ms: f64) -> f64 {
        lock(&self.inner).shape_hold_in(now_ms).unwrap_or(-1.0)
    }

    /// Whether a finger has rested still long enough at `now_ms` to be a
    /// long press; that finger becomes it.
    pub fn long_press(&self, now_ms: f64) -> bool {
        lock(&self.inner).long_press(now_ms)
    }

    /// Whether finger scrolling and zooming must wait at `now_ms`.
    pub fn scroll_blocked(&self, now_ms: f64) -> bool {
        lock(&self.inner).scroll_blocked(now_ms)
    }

    /// Forgets the touches that are down.
    pub fn reset(&self) {
        lock(&self.inner).reset();
    }

    /// The held finger lets go at `t_ms` without lifting (a tap on its
    /// chip): it counts as a palm until it lifts. True when there was one.
    pub fn let_go_held_finger(&self, t_ms: f64) -> bool {
        lock(&self.inner).let_go_held_finger(t_ms)
    }

    /// The ids of the touches that are down, to check against the touches
    /// the app still has: cancel one whose end never came.
    pub fn down_ids(&self) -> Vec<u64> {
        lock(&self.inner).down_ids()
    }

    /// Debug builds: saves every gesture to a JSON file in `dir`, to play it
    /// back in the core's tests (`docs/perf/touch-recordings.md`); `None`
    /// stops.
    pub fn record_to(&self, dir: Option<String>) {
        lock(&self.inner).record_to(dir.map(std::path::PathBuf::from));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_held_finger_through_the_binding() {
        let m = TouchModel::new();
        m.set_rules(TouchRules {
            finger_drawing: false,
            palm_radius_pt: 40.0,
            undo_tap: true,
            redo_tap: true,
            read_mode: false,
            hold_to_shape: TouchHoldToShape::Short,
            writing_hand: None,
        });
        let finger = |phase, t| {
            m.touch(
                2,
                TouchPointer::Finger,
                phase,
                400.0,
                500.0,
                Some(10.0),
                t,
                false,
            )
        };
        assert_eq!(finger(TouchPhase::Down, 0.0), TouchMeaning::Scroll);
        assert_eq!(finger(TouchPhase::Up, 10.0), TouchMeaning::Scroll);
        assert_eq!(
            m.touch(
                1,
                TouchPointer::Pen,
                TouchPhase::Down,
                0.0,
                0.0,
                None,
                20.0,
                false
            ),
            TouchMeaning::DrawingStroke
        );
        assert!(m.scroll_blocked(21.0));
        assert_eq!(finger(TouchPhase::Down, 30.0), TouchMeaning::HeldFinger);
        // Far from the pen: next to it, it would be the writing hand's palm.
        assert_eq!(m.held_finger(), vec![400.0, 500.0]);
        assert_eq!(m.tap(2, 1, 40.0, 40.0), TouchTapAction::Nothing);
        m.reset();
        assert!(m.held_finger().is_empty());
        assert_eq!(m.double_tap_fingers(), 1);
        assert_eq!(m.switch_zoom(2.0, 1.0), 1.0);
        assert_eq!(
            m.zoom_limits(2.0, None),
            TouchZoomLimits { min: 1.0, max: 8.0 }
        );
    }
}
