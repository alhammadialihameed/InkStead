// SPDX-License-Identifier: GPL-3.0-or-later

//! The touch model (ADR 0001): the apps report every touch on a page and
//! the core says what it is, so the same touch means the same thing on
//! every device. Words as in `GLOSSARY.md` (Touch input).

use crate::ink::modifier::MOVE_LIMIT_PT;

type P = (f64, f64);

/// For this long after the pen lifts (ms), a finger that lands is a palm
/// (PEN-04).
pub const PEN_GUARD_MS: f64 = 300.0;

/// What touched the page.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Pointer {
    Pen,
    Finger,
    Mouse,
}

/// Where a touch is in its life.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Phase {
    Down,
    Move,
    Up,
    /// The system took the touch away.
    Cancel,
}

/// One report of a touch. Positions and radius in pt, time in ms on the
/// app's clock.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Touch {
    pub id: u64,
    pub pointer: Pointer,
    pub phase: Phase,
    pub at: P,
    /// The contact radius, when the platform reports one.
    pub radius: Option<f64>,
    pub t_ms: f64,
}

/// What a touch is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Meaning {
    DrawingStroke,
    Scroll,
    Palm,
    HeldFinger,
}

/// The palm size by default (pt of contact radius): touches at least this
/// large are a palm (PEN-04, Medium).
pub const PALM_RADIUS_PT: f64 = 40.0;

/// The settings the rules read; the app sets them and a change applies at
/// once.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct TouchSettings {
    /// One finger draws instead of scrolling (finger drawing).
    pub finger_drawing: bool,
    /// Touches with a contact radius from this size (pt) are a palm.
    pub palm_radius_pt: f64,
}

impl Default for TouchSettings {
    fn default() -> Self {
        TouchSettings {
            finger_drawing: false,
            palm_radius_pt: PALM_RADIUS_PT,
        }
    }
}

/// A touch that is down: what it is and where it landed.
#[derive(Clone, Copy, Debug, PartialEq)]
struct DownTouch {
    id: u64,
    meaning: Meaning,
    start: P,
    /// It moved past [`MOVE_LIMIT_PT`] at some point.
    travelled: bool,
}

/// Follows the touches of one page and says what each one is.
#[derive(Clone, Debug, Default)]
pub struct TouchModel {
    settings: TouchSettings,
    /// The touches that are down.
    down: Vec<DownTouch>,
    /// The pen touch of the stroke in progress.
    pen: Option<u64>,
    /// When the pen last lifted.
    pen_up_ms: Option<f64>,
}

impl TouchModel {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn set_settings(&mut self, settings: TouchSettings) {
        self.settings = settings;
    }

    /// Reports one touch and answers what it is.
    pub fn touch(&mut self, touch: Touch) -> Meaning {
        let meaning = match touch.phase {
            Phase::Down => {
                let meaning = self.landed(&touch);
                self.down.push(DownTouch {
                    id: touch.id,
                    meaning,
                    start: touch.at,
                    travelled: false,
                });
                meaning
            }
            Phase::Move => self.moved(&touch),
            Phase::Up | Phase::Cancel => self.meaning_of(touch.id),
        };
        if matches!(touch.phase, Phase::Up | Phase::Cancel) {
            self.down.retain(|d| d.id != touch.id);
            if self.pen == Some(touch.id) {
                self.pen = None;
                self.pen_up_ms = Some(touch.t_ms);
            }
        }
        meaning
    }

    fn landed(&mut self, touch: &Touch) -> Meaning {
        match touch.pointer {
            Pointer::Pen => {
                self.pen = Some(touch.id);
                self.hold_a_resting_finger();
                Meaning::DrawingStroke
            }
            // Click and drag draws, as on the Mac; it leaves fingers alone.
            Pointer::Mouse => Meaning::DrawingStroke,
            Pointer::Finger if self.is_palm_sized(touch) => Meaning::Palm,
            // One held finger at a time; any other finger is a palm.
            Pointer::Finger if self.pen.is_some() && self.held_finger().is_none() => {
                Meaning::HeldFinger
            }
            Pointer::Finger if self.pen.is_some() => Meaning::Palm,
            Pointer::Finger if self.just_lifted(touch.t_ms) => Meaning::Palm,
            Pointer::Finger if self.settings.finger_drawing && !self.finger_draws() => {
                Meaning::DrawingStroke
            }
            Pointer::Finger => Meaning::Scroll,
        }
    }

    /// The pen lands while a finger rests still on the page: that finger
    /// was waiting for it and is the held finger now. A finger that already
    /// scrolled stays a scroll.
    fn hold_a_resting_finger(&mut self) {
        if self.held_finger().is_some() {
            return;
        }
        if let Some(d) = self
            .down
            .iter_mut()
            .find(|d| d.meaning == Meaning::Scroll && !d.travelled)
        {
            d.meaning = Meaning::HeldFinger;
        }
    }

    fn is_palm_sized(&self, touch: &Touch) -> bool {
        touch
            .radius
            .is_some_and(|r| r >= self.settings.palm_radius_pt)
    }

    /// A held finger that moves past [`MOVE_LIMIT_PT`] lets go and is a palm
    /// from then on: it never scrolls. A finger that grows to palm size (a
    /// hand coming down) is a palm from then on.
    fn moved(&mut self, touch: &Touch) -> Meaning {
        let palm_sized = touch.pointer == Pointer::Finger && self.is_palm_sized(touch);
        let Some(d) = self.down.iter_mut().find(|d| d.id == touch.id) else {
            return Meaning::Palm;
        };
        if (touch.at.0 - d.start.0).hypot(touch.at.1 - d.start.1) > MOVE_LIMIT_PT {
            d.travelled = true;
        }
        if matches!(d.meaning, Meaning::Scroll | Meaning::HeldFinger)
            && (palm_sized || (d.meaning == Meaning::HeldFinger && d.travelled))
        {
            d.meaning = Meaning::Palm;
        }
        d.meaning
    }

    /// Whether the pen lifted less than [`PEN_GUARD_MS`] before `t_ms`.
    fn just_lifted(&self, t_ms: f64) -> bool {
        self.pen_up_ms.is_some_and(|up| t_ms - up < PEN_GUARD_MS)
    }

    fn meaning_of(&self, id: u64) -> Meaning {
        self.down
            .iter()
            .find(|d| d.id == id)
            .map_or(Meaning::Palm, |d| d.meaning)
    }

    /// Whether a finger (or the mouse) draws a stroke now.
    fn finger_draws(&self) -> bool {
        self.down
            .iter()
            .any(|d| d.meaning == Meaning::DrawingStroke && Some(d.id) != self.pen)
    }

    /// Whether finger scrolling and zooming must wait at `now_ms`: the pen
    /// writes or just lifted, a palm rests or a finger is held.
    pub fn scroll_blocked(&self, now_ms: f64) -> bool {
        self.pen.is_some()
            || self.just_lifted(now_ms)
            || self
                .down
                .iter()
                .any(|d| matches!(d.meaning, Meaning::Palm | Meaning::HeldFinger))
    }

    /// Forgets the touches that are down (the page lost its touches).
    pub fn reset(&mut self) {
        self.down.clear();
        self.pen = None;
    }

    /// Where the held finger landed, while there is one (for the chip).
    pub fn held_finger(&self) -> Option<P> {
        self.down
            .iter()
            .find(|d| d.meaning == Meaning::HeldFinger)
            .map(|d| d.start)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A recorded touch: who, phase, x, y, radius, time.
    type Rec = (u64, Pointer, Phase, f64, f64, Option<f64>, f64);

    const PEN: Pointer = Pointer::Pen;
    const FINGER: Pointer = Pointer::Finger;
    use Phase::{Down, Move, Up};

    fn play(model: &mut TouchModel, recorded: &[Rec]) -> Vec<Meaning> {
        recorded
            .iter()
            .map(|&(id, pointer, phase, x, y, radius, t_ms)| {
                model.touch(Touch {
                    id,
                    pointer,
                    phase,
                    at: (x, y),
                    radius,
                    t_ms,
                })
            })
            .collect()
    }

    #[test]
    fn a_finger_drag_without_a_pen_is_a_scroll() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 300.0, 500.0, Some(12.0), 0.0),
                (1, FINGER, Move, 300.0, 480.0, Some(12.0), 16.0),
                (1, FINGER, Move, 300.0, 420.0, Some(12.0), 32.0),
                (1, FINGER, Up, 300.0, 400.0, Some(12.0), 48.0),
            ],
        );
        assert!(
            meanings.iter().all(|m| *m == Meaning::Scroll),
            "{meanings:?}"
        );
    }

    #[test]
    fn a_still_finger_while_the_pen_writes_is_a_held_finger() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (1, PEN, Move, 120.0, 102.0, None, 8.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 20.0),
                (1, PEN, Move, 200.0, 110.0, None, 40.0),
                (2, FINGER, Move, 403.0, 602.0, Some(12.0), 50.0),
                (1, PEN, Up, 260.0, 112.0, None, 80.0),
                (2, FINGER, Up, 403.0, 602.0, Some(12.0), 120.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H};
        assert_eq!(meanings, [D, D, H, D, H, D, H]);
    }

    #[test]
    fn a_finger_just_after_the_pen_lifts_is_a_palm() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (1, PEN, Up, 200.0, 100.0, None, 100.0),
                // The side of the hand comes down as the pen lifts.
                (2, FINGER, Down, 300.0, 300.0, Some(12.0), 250.0),
                (2, FINGER, Move, 300.0, 200.0, Some(12.0), 450.0),
                (2, FINGER, Up, 300.0, 150.0, Some(12.0), 500.0),
                // Past the guard a finger scrolls again.
                (
                    3,
                    FINGER,
                    Down,
                    300.0,
                    300.0,
                    Some(12.0),
                    100.0 + PEN_GUARD_MS + 1.0,
                ),
            ],
        );
        use Meaning::{DrawingStroke as D, Palm, Scroll};
        assert_eq!(meanings, [D, D, Palm, Palm, Palm, Scroll]);
    }

    #[test]
    fn a_large_contact_is_a_palm() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 300.0, 500.0, Some(45.0), 0.0),
                (1, FINGER, Move, 300.0, 400.0, Some(45.0), 16.0),
                (2, FINGER, Down, 600.0, 500.0, Some(35.0), 20.0),
                (1, FINGER, Up, 300.0, 400.0, Some(45.0), 32.0),
                (2, FINGER, Up, 600.0, 500.0, Some(35.0), 40.0),
            ],
        );
        use Meaning::{Palm, Scroll};
        assert_eq!(meanings, [Palm, Palm, Scroll, Palm, Scroll]);

        // A smaller palm size makes the same touch a palm.
        model.set_settings(TouchSettings {
            palm_radius_pt: 34.0,
            ..TouchSettings::default()
        });
        let meanings = play(
            &mut model,
            &[(3, FINGER, Down, 600.0, 500.0, Some(35.0), 100.0)],
        );
        assert_eq!(meanings, [Palm]);
    }

    #[test]
    fn with_finger_drawing_one_finger_draws() {
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            finger_drawing: true,
            ..TouchSettings::default()
        });
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 300.0, 500.0, Some(12.0), 0.0),
                (1, FINGER, Move, 340.0, 500.0, Some(12.0), 16.0),
                // A second finger is not a second stroke.
                (2, FINGER, Down, 600.0, 500.0, Some(12.0), 20.0),
                (2, FINGER, Up, 600.0, 500.0, Some(12.0), 30.0),
                (1, FINGER, Up, 380.0, 500.0, Some(12.0), 32.0),
            ],
        );
        use Meaning::{DrawingStroke as D, Scroll};
        assert_eq!(meanings, [D, D, Scroll, Scroll, D]);
        assert_eq!(model.held_finger(), None);
    }

    #[test]
    fn a_held_finger_that_moves_or_a_second_finger_is_a_palm() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 10.0),
                (3, FINGER, Down, 500.0, 600.0, Some(12.0), 12.0),
                (2, FINGER, Move, 406.0, 606.0, Some(12.0), 20.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Palm};
        assert_eq!(meanings, [D, H, Palm, H]);
        assert_eq!(model.held_finger(), Some((400.0, 600.0)));

        // Past 10 pt it lets go, and it never scrolls while the pen writes.
        let meanings = play(
            &mut model,
            &[
                (2, FINGER, Move, 400.0, 640.0, Some(12.0), 30.0),
                (2, FINGER, Move, 400.0, 600.0, Some(12.0), 40.0),
            ],
        );
        assert_eq!(meanings, [Palm, Palm]);
        assert_eq!(model.held_finger(), None);
    }

    #[test]
    fn a_finger_on_its_own_is_never_a_held_finger() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 400.0, 600.0, Some(12.0), 0.0),
                (1, FINGER, Move, 401.0, 600.0, Some(12.0), 500.0),
            ],
        );
        assert_eq!(meanings, [Meaning::Scroll, Meaning::Scroll]);
        assert_eq!(model.held_finger(), None);
    }

    #[test]
    fn a_still_finger_resting_when_the_pen_lands_becomes_the_held_finger() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 400.0, 600.0, Some(12.0), 0.0),
                (1, FINGER, Move, 404.0, 603.0, Some(12.0), 300.0),
                (2, PEN, Down, 100.0, 100.0, None, 600.0),
                (1, FINGER, Move, 405.0, 603.0, Some(12.0), 610.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Scroll};
        assert_eq!(meanings, [Scroll, Scroll, D, H]);
        assert_eq!(model.held_finger(), Some((400.0, 600.0)));
    }

    #[test]
    fn a_finger_that_scrolled_stays_a_scroll_when_the_pen_lands() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 400.0, 600.0, Some(12.0), 0.0),
                (1, FINGER, Move, 400.0, 560.0, Some(12.0), 50.0),
                (1, FINGER, Move, 400.0, 600.0, Some(12.0), 100.0),
                (2, PEN, Down, 100.0, 100.0, None, 200.0),
                (1, FINGER, Move, 400.0, 600.0, Some(12.0), 210.0),
            ],
        );
        use Meaning::{DrawingStroke as D, Scroll};
        assert_eq!(meanings, [Scroll, Scroll, Scroll, D, Scroll]);
        assert_eq!(model.held_finger(), None);
    }

    #[test]
    fn a_touch_that_grows_to_palm_size_is_a_palm() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 400.0, 600.0, Some(20.0), 0.0),
                (1, FINGER, Move, 400.0, 600.0, Some(42.0), 30.0),
                (1, FINGER, Move, 400.0, 600.0, Some(20.0), 60.0),
            ],
        );
        use Meaning::{Palm, Scroll};
        assert_eq!(meanings, [Scroll, Palm, Palm]);
        assert!(model.scroll_blocked(70.0));
    }

    #[test]
    fn scrolling_waits_while_the_pen_writes_or_a_palm_rests() {
        let mut model = TouchModel::new();
        assert!(!model.scroll_blocked(0.0));
        play(&mut model, &[(1, PEN, Down, 100.0, 100.0, None, 0.0)]);
        assert!(model.scroll_blocked(10.0), "the pen writes");
        play(&mut model, &[(1, PEN, Up, 100.0, 100.0, None, 100.0)]);
        assert!(
            model.scroll_blocked(100.0 + PEN_GUARD_MS - 1.0),
            "the pen just lifted"
        );
        assert!(!model.scroll_blocked(100.0 + PEN_GUARD_MS + 1.0));
        play(
            &mut model,
            &[(2, FINGER, Down, 300.0, 300.0, Some(50.0), 1000.0)],
        );
        assert!(model.scroll_blocked(1010.0), "a palm rests");
        play(
            &mut model,
            &[(2, FINGER, Up, 300.0, 300.0, Some(50.0), 1100.0)],
        );
        assert!(!model.scroll_blocked(1110.0));
        // A finger on its own does not block itself.
        play(
            &mut model,
            &[(3, FINGER, Down, 300.0, 300.0, Some(12.0), 1200.0)],
        );
        assert!(!model.scroll_blocked(1210.0));
    }

    #[test]
    fn reset_forgets_every_touch() {
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 10.0),
            ],
        );
        model.reset();
        assert_eq!(model.held_finger(), None);
        let meanings = play(
            &mut model,
            &[(3, FINGER, Down, 300.0, 300.0, Some(12.0), 2000.0)],
        );
        assert_eq!(meanings, [Meaning::Scroll]);
    }

    #[test]
    fn a_mouse_draws_and_leaves_fingers_alone() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, Pointer::Mouse, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 10.0),
                (1, Pointer::Mouse, Up, 200.0, 100.0, None, 50.0),
                (3, FINGER, Down, 400.0, 600.0, Some(12.0), 60.0),
            ],
        );
        use Meaning::{DrawingStroke as D, Scroll};
        assert_eq!(meanings, [D, Scroll, D, Scroll]);
    }
}
