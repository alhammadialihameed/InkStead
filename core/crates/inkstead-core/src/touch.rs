// SPDX-License-Identifier: GPL-3.0-or-later

//! The touch model (ADR 0001): the apps report every touch on a page and
//! the core says what it is, so the same touch means the same thing on
//! every device. Words as in `GLOSSARY.md` (Touch input).

use crate::ink::modifier::MOVE_LIMIT_PT;
use crate::touch_recording::RecordedPage;

type P = (f64, f64);

/// For this long after the pen lifts (ms), a finger that lands is a palm
/// (PEN-04).
pub const PEN_GUARD_MS: f64 = 300.0;

/// A finger that lifts within this time (ms), having moved at most
/// [`MOVE_LIMIT_PT`], tapped.
pub const FINGER_TAP_MS: f64 = 500.0;

/// The pen or the mouse tapped when it lifts within this time (ms), having
/// moved at most [`PEN_TAP_SLOP_PT`]: a short dash is still a stroke.
pub const PEN_TAP_MS: f64 = 350.0;
pub const PEN_TAP_SLOP_PT: f64 = 4.0;

/// A finger resting still this long (ms) is a long press.
pub const LONG_PRESS_MS: f64 = 500.0;

/// A drawing stroke whose end moves less than this (pt) is resting, for
/// hold to shape.
pub const HOLD_SLOP_PT: f64 = 3.0;

/// A finger is resting while its end moves less than this (pt), more than
/// a hand's tremor and less than a slow start of a scroll (#247).
pub const STILL_SLOP_PT: f64 = 2.0;

/// A finger that moved within this time (ms) is on its way: not a long
/// press, and not the held finger when the pen lands (#247: a scroll that
/// starts slowly). A finger that has not moved since it landed rests.
pub const STILL_MS: f64 = 150.0;

/// Hold to shape (PEN-18): how long a drawing stroke must rest at its end
/// to become a shape.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub enum HoldToShape {
    Off,
    /// Half a second.
    #[default]
    Short,
    /// A second.
    Long,
}

impl HoldToShape {
    pub fn delay_ms(self) -> Option<f64> {
        match self {
            HoldToShape::Off => None,
            HoldToShape::Short => Some(500.0),
            HoldToShape::Long => Some(1000.0),
        }
    }
}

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
    /// An object is under the touch: a table, text box, link, checkbox,
    /// tape, image or the like. The app knows; read on `Down`.
    pub on_object: bool,
}

/// What a touch is.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Meaning {
    DrawingStroke,
    Scroll,
    Palm,
    HeldFinger,
    /// A tap on an object: the app acts on the object (a finger edits a
    /// table cell or text box, follows a link, toggles a checkbox or tape,
    /// selects an image; the pen toggles tape and checkboxes). Said when the
    /// touch lifts; until then it is what it would otherwise be, so a drag
    /// on an object still scrolls or draws.
    ObjectTap,
    /// A finger that rested still: the page shows its menu. It never
    /// scrolls, draws or taps afterwards.
    LongPress,
}

/// Zoom limits in a notebook, as fractions of page width (50 % to 400 %).
pub const NOTEBOOK_ZOOM: (f64, f64) = (0.5, 4.0);
/// Zoom limits on a whiteboard (10 % to 800 %).
pub const WHITEBOARD_ZOOM: (f64, f64) = (0.1, 8.0);

/// A zoom within this fraction of page width counts as page width.
pub const PAGE_WIDTH_TOLERANCE: f64 = 0.02;

/// What a tap with fingers does.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TapAction {
    /// An undo tap: two fingers.
    Undo,
    /// Three fingers.
    Redo,
    /// A double tap in a notebook: page width, or back to the previous zoom.
    SwitchZoom,
    /// A double tap on a whiteboard: fit everything.
    FitEverything,
    /// The tap means nothing now (or the pen is writing).
    Nothing,
}

/// The palm size by default (pt of contact radius): touches at least this
/// large are a palm (PEN-04, Medium).
pub const PALM_RADIUS_PT: f64 = 40.0;

/// The writing hand's palm lands this close to the pen at most (pt): a finger
/// farther away is the other hand's, so it can be the held finger (PEN-31).
pub const PALM_AREA_PT: f64 = 250.0;
/// How far the palm area reaches across the pen's x to the other side (pt): a
/// little finger curls in just past the tip.
pub const PALM_SIDE_SLACK_PT: f64 = 35.0;
/// How far above the pen the palm area reaches (pt), for a hooked grip; below
/// the pen it reaches the whole [`PALM_AREA_PT`].
pub const PALM_ABOVE_PT: f64 = 120.0;
/// With no writing hand set, the palm area starts this far below the pen (pt):
/// a palm rests below the tip, and a finger level with it is the other hand's.
pub const PALM_BELOW_PT: f64 = 20.0;
/// With no writing hand set, the palm area reaches this far (pt): it lies on
/// both sides, and on a phone a wider one leaves no room for a held finger.
pub const PALM_AREA_NO_HAND_PT: f64 = 180.0;

/// The palm size setting (PEN-04), per device.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub enum PalmSize {
    /// Smaller contacts already count as a palm.
    Small,
    #[default]
    Medium,
    /// Only large contacts count as a palm.
    Large,
}

impl PalmSize {
    /// Touches with at least this contact radius (pt) are a palm. Small
    /// stays above the iPad simulator's synthesized touches, about 32 pt.
    pub fn radius_pt(self) -> f64 {
        match self {
            PalmSize::Small => 34.0,
            PalmSize::Medium => PALM_RADIUS_PT,
            PalmSize::Large => 52.0,
        }
    }
}

/// The hand that holds the pen (UI-06, "Writing hand"): the palm of that
/// hand rests on its side of the pen.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Hand {
    Left,
    Right,
}

/// The settings the rules read; the app sets them and a change applies at
/// once.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct TouchSettings {
    /// One finger draws instead of scrolling (finger drawing).
    pub finger_drawing: bool,
    /// Touches with a contact radius from this size (pt) are a palm.
    pub palm_radius_pt: f64,
    /// A tap with two fingers undoes.
    pub undo_tap: bool,
    /// A tap with three fingers redoes.
    pub redo_tap: bool,
    /// Read mode: nothing draws, the pen scrolls like a finger (PAG-20).
    pub read_mode: bool,
    /// How long a drawing stroke rests before it becomes a shape.
    pub hold_to_shape: HoldToShape,
}

impl Default for TouchSettings {
    fn default() -> Self {
        TouchSettings {
            finger_drawing: false,
            palm_radius_pt: PALM_RADIUS_PT,
            undo_tap: true,
            redo_tap: true,
            read_mode: false,
            hold_to_shape: HoldToShape::Short,
        }
    }
}

/// A touch that is down: what it is and where it landed.
#[derive(Clone, Copy, Debug, PartialEq)]
struct DownTouch {
    id: u64,
    pointer: Pointer,
    meaning: Meaning,
    start: P,
    start_ms: f64,
    /// Where it is now.
    at: P,
    /// It moved past [`MOVE_LIMIT_PT`] at some point.
    travelled: bool,
    /// The farthest it moved from where it landed (pt).
    farthest: f64,
    on_object: bool,
    /// Another finger was down at the same time: not a tap of its own (two
    /// fingers tapping is a gesture). Palms don't count, nor the pen.
    crowded: bool,
    /// Where and when its end last moved more than [`HOLD_SLOP_PT`].
    rest_at: P,
    rest_ms: f64,
    /// Where and when its end last moved more than [`STILL_SLOP_PT`].
    still_at: P,
    still_ms: f64,
}

impl DownTouch {
    /// Not on its way at `now_ms`: it has not moved more than
    /// [`STILL_SLOP_PT`] since it landed, or not in the last [`STILL_MS`].
    fn resting(&self, now_ms: f64) -> bool {
        self.still_ms == self.start_ms || now_ms - self.still_ms >= STILL_MS
    }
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
    /// When a palm or held finger last landed, changed or lifted.
    palm_ms: Option<f64>,
    /// The page is a whiteboard.
    whiteboard: bool,
    /// The hand that holds the pen, when the person said: a finger in the
    /// palm area on its side of the pen is that hand's palm, never the held
    /// finger. `None`: the palm area is on both sides, below the pen.
    writing_hand: Option<Hand>,
    /// The zoom a double tap left for page width, with that page width.
    previous_zoom: Option<(f64, f64)>,
    /// Saves every gesture to a file, for playing it back in the tests.
    recorder: Option<crate::touch_recording::Recorder>,
}

impl TouchModel {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn set_settings(&mut self, settings: TouchSettings) {
        self.settings = settings;
    }

    pub fn set_whiteboard(&mut self, whiteboard: bool) {
        self.whiteboard = whiteboard;
    }

    pub fn set_writing_hand(&mut self, hand: Option<Hand>) {
        self.writing_hand = hand;
    }

    /// Records every gesture to a file in `dir` (one file each, written when
    /// every touch has lifted), or stops recording with `None`.
    pub fn record_to(&mut self, dir: Option<std::path::PathBuf>) {
        self.recorder = dir.map(crate::touch_recording::Recorder::new);
    }

    /// Reports one touch and answers what it is.
    pub fn touch(&mut self, touch: Touch) -> Meaning {
        let meaning = match touch.phase {
            Phase::Down => {
                let meaning = self.landed(&touch);
                self.note_palm(meaning, touch.t_ms);
                let finger = |pointer: Pointer, meaning: Meaning| {
                    pointer == Pointer::Finger && meaning != Meaning::Palm
                };
                let mut crowded = false;
                if finger(touch.pointer, meaning) {
                    for d in &mut self.down {
                        if finger(d.pointer, d.meaning) {
                            d.crowded = true;
                            crowded = true;
                        }
                    }
                }
                self.down.push(DownTouch {
                    id: touch.id,
                    pointer: touch.pointer,
                    meaning,
                    start: touch.at,
                    start_ms: touch.t_ms,
                    at: touch.at,
                    travelled: false,
                    farthest: 0.0,
                    on_object: touch.on_object,
                    crowded,
                    rest_at: touch.at,
                    rest_ms: touch.t_ms,
                    still_at: touch.at,
                    still_ms: touch.t_ms,
                });
                meaning
            }
            Phase::Move => {
                let meaning = self.moved(&touch);
                self.note_palm(meaning, touch.t_ms);
                meaning
            }
            Phase::Up => {
                self.moved(&touch);
                let meaning = self.lifted(&touch);
                self.note_palm(meaning, touch.t_ms);
                meaning
            }
            Phase::Cancel => {
                let meaning = self.meaning_of(touch.id);
                self.note_palm(meaning, touch.t_ms);
                meaning
            }
        };
        if matches!(touch.phase, Phase::Up | Phase::Cancel) {
            self.down.retain(|d| d.id != touch.id);
            if self.pen == Some(touch.id) {
                self.pen = None;
                self.pen_up_ms = Some(touch.t_ms);
            }
        }
        if let Some(recorder) = &mut self.recorder {
            let all_lifted = self.down.is_empty();
            let page = RecordedPage {
                whiteboard: self.whiteboard,
                writing_hand: self.writing_hand,
            };
            recorder.note(&touch, meaning, self.settings, page, all_lifted);
        }
        meaning
    }

    fn landed(&mut self, touch: &Touch) -> Meaning {
        let meaning = self.landing(touch);
        if touch.pointer == Pointer::Pen && meaning == Meaning::DrawingStroke {
            self.pen = Some(touch.id);
            self.hold_a_resting_finger(touch.t_ms, touch.at);
        }
        meaning
    }

    /// Whether a touch that lands now would draw a stroke; asking changes
    /// nothing (#198: a pen on a page shown as a picture makes it live).
    pub fn would_draw(&self, pointer: Pointer, radius: Option<f64>, t_ms: f64) -> bool {
        let touch = Touch {
            id: u64::MAX,
            pointer,
            phase: Phase::Down,
            at: (0.0, 0.0),
            radius,
            t_ms,
            on_object: false,
        };
        self.landing(&touch) == Meaning::DrawingStroke
    }

    /// What a touch that lands now is.
    fn landing(&self, touch: &Touch) -> Meaning {
        if self.settings.read_mode {
            // Nothing draws: the pen and the mouse scroll like a finger.
            return if touch.pointer == Pointer::Finger && self.is_palm_sized_touch(touch) {
                Meaning::Palm
            } else {
                Meaning::Scroll
            };
        }
        match touch.pointer {
            Pointer::Pen => Meaning::DrawingStroke,
            // Click and drag draws, as on the Mac; it leaves fingers alone.
            Pointer::Mouse => Meaning::DrawingStroke,
            Pointer::Finger if self.is_palm_sized_touch(touch) => Meaning::Palm,
            // The writing hand's palm comes down next to the pen (PEN-31).
            Pointer::Finger
                if self
                    .pen_at()
                    .is_some_and(|pen| self.in_palm_area(touch.at, pen)) =>
            {
                Meaning::Palm
            }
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

    /// The pen lands at `pen` while a finger rests still on the page: that
    /// finger was waiting for it and is the held finger now. A finger that
    /// already scrolled, or is on its way (moved in the last [`STILL_MS`]),
    /// stays a scroll (#247). A finger resting in the palm area next to the
    /// pen is the writing hand's palm (PEN-31); a scrolling one stays a
    /// scroll there too, so a pen grazing the glass never stops a scroll.
    fn hold_a_resting_finger(&mut self, now_ms: f64, pen: P) {
        let palms: Vec<u64> = self
            .down
            .iter()
            .filter(|d| {
                d.pointer == Pointer::Finger
                    && d.meaning == Meaning::Scroll
                    && !d.travelled
                    && d.resting(now_ms)
                    && self.in_palm_area(d.at, pen)
            })
            .map(|d| d.id)
            .collect();
        for d in &mut self.down {
            if palms.contains(&d.id) {
                d.meaning = Meaning::Palm;
            }
        }
        if self.held_finger().is_some() {
            return;
        }
        if let Some(d) = self
            .down
            .iter_mut()
            .find(|d| d.meaning == Meaning::Scroll && !d.travelled && d.resting(now_ms))
        {
            d.meaning = Meaning::HeldFinger;
        }
    }

    /// Where the pen is while it writes.
    fn pen_at(&self) -> Option<P> {
        let pen = self.pen?;
        self.down.iter().find(|d| d.id == pen).map(|d| d.at)
    }

    /// Whether `at` is in the writing hand's palm area around the pen at
    /// `pen`, as the person sees the screen: within [`PALM_AREA_PT`], not more
    /// than [`PALM_ABOVE_PT`] above the pen, and on the hand's side of the pen
    /// with [`PALM_SIDE_SLACK_PT`] across it. With no hand set, on either side,
    /// from [`PALM_BELOW_PT`] below the pen, within [`PALM_AREA_NO_HAND_PT`].
    fn in_palm_area(&self, at: P, pen: P) -> bool {
        let (dx, dy) = (at.0 - pen.0, at.1 - pen.1);
        if dx.hypot(dy) > PALM_AREA_PT || dy < -PALM_ABOVE_PT {
            return false;
        }
        match self.writing_hand {
            Some(Hand::Right) => dx >= -PALM_SIDE_SLACK_PT,
            Some(Hand::Left) => dx <= PALM_SIDE_SLACK_PT,
            None => dy >= PALM_BELOW_PT && dx.hypot(dy) <= PALM_AREA_NO_HAND_PT,
        }
    }

    fn is_palm_sized_touch(&self, touch: &Touch) -> bool {
        touch.radius.is_some_and(|r| self.is_palm_sized(r))
    }

    /// Whether a contact of this radius (pt) is a palm by its size alone,
    /// so a scroll or pinch never takes it in.
    pub fn is_palm_sized(&self, radius: f64) -> bool {
        radius >= self.settings.palm_radius_pt
    }

    /// A held finger that moves past [`MOVE_LIMIT_PT`] lets go and is a palm
    /// from then on: it never scrolls. A finger that grows to palm size (a
    /// hand coming down) is a palm from then on.
    fn moved(&mut self, touch: &Touch) -> Meaning {
        let palm_sized = touch.pointer == Pointer::Finger && self.is_palm_sized_touch(touch);
        let Some(d) = self.down.iter_mut().find(|d| d.id == touch.id) else {
            return Meaning::Palm;
        };
        let distance = (touch.at.0 - d.start.0).hypot(touch.at.1 - d.start.1);
        d.at = touch.at;
        d.farthest = d.farthest.max(distance);
        if (touch.at.0 - d.rest_at.0).hypot(touch.at.1 - d.rest_at.1) > HOLD_SLOP_PT {
            d.rest_at = touch.at;
            d.rest_ms = touch.t_ms;
        }
        if (touch.at.0 - d.still_at.0).hypot(touch.at.1 - d.still_at.1) > STILL_SLOP_PT {
            d.still_at = touch.at;
            d.still_ms = touch.t_ms;
        }
        if distance > MOVE_LIMIT_PT {
            d.travelled = true;
        }
        if matches!(d.meaning, Meaning::Scroll | Meaning::HeldFinger)
            && (palm_sized || (d.meaning == Meaning::HeldFinger && d.travelled))
        {
            d.meaning = Meaning::Palm;
        }
        d.meaning
    }

    fn note_palm(&mut self, meaning: Meaning, t_ms: f64) {
        if matches!(meaning, Meaning::Palm | Meaning::HeldFinger) {
            self.palm_ms = Some(t_ms);
        }
    }

    /// A touch lifts: a quick tap on an object without moving is an object
    /// tap. Palms and held fingers never are, so nothing is tapped while
    /// the pen writes.
    fn lifted(&self, touch: &Touch) -> Meaning {
        let Some(d) = self.down.iter().find(|d| d.id == touch.id) else {
            return Meaning::Palm;
        };
        let (slop, time) = match d.pointer {
            Pointer::Finger => (MOVE_LIMIT_PT, FINGER_TAP_MS),
            Pointer::Pen | Pointer::Mouse => (PEN_TAP_SLOP_PT, PEN_TAP_MS),
        };
        let tapped = d.on_object
            && !d.crowded
            && matches!(d.meaning, Meaning::Scroll | Meaning::DrawingStroke)
            && d.farthest <= slop
            && touch.t_ms - d.start_ms <= time;
        if tapped {
            Meaning::ObjectTap
        } else {
            d.meaning
        }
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

    /// What a tap with `fingers` fingers, `taps` times, from its first
    /// touch at `start_ms` to its end at `end_ms` does. A tap counts only
    /// when the pen did not write during it or just before it, and no palm
    /// or held finger was part of it.
    pub fn tap(&self, fingers: u32, taps: u32, start_ms: f64, end_ms: f64) -> TapAction {
        let pen_during = self.pen.is_some()
            || self
                .pen_up_ms
                .is_some_and(|up| up + PEN_GUARD_MS > start_ms && up <= end_ms);
        let palm_during = self
            .down
            .iter()
            .any(|d| matches!(d.meaning, Meaning::Palm | Meaning::HeldFinger))
            || self.palm_ms.is_some_and(|t| t >= start_ms && t <= end_ms);
        if pen_during || palm_during {
            return TapAction::Nothing;
        }
        match (fingers, taps) {
            (2, 1) if self.settings.undo_tap => TapAction::Undo,
            (3, 1) if self.settings.redo_tap => TapAction::Redo,
            (f, 2) if f == self.double_tap_fingers() && self.whiteboard => TapAction::FitEverything,
            (f, 2) if f == self.double_tap_fingers() => TapAction::SwitchZoom,
            _ => TapAction::Nothing,
        }
    }

    /// The zoom a double tap goes to from `current`: page width, or back
    /// to the previous zoom when it is at page width already. The previous
    /// zoom only counts for the page width it was left at.
    pub fn switch_zoom(&mut self, current: f64, page_width: f64) -> f64 {
        let at_page_width = (current / page_width - 1.0).abs() < PAGE_WIDTH_TOLERANCE;
        if !at_page_width {
            self.previous_zoom = Some((current, page_width));
            return page_width;
        }
        match self.previous_zoom {
            Some((zoom, width)) if (width / page_width - 1.0).abs() < PAGE_WIDTH_TOLERANCE => zoom,
            _ => page_width,
        }
    }

    /// The smallest and largest zoom: of page width (`page_width` is the
    /// zoom at which the page fills the view) in a notebook, absolute on a
    /// whiteboard. `whole_page`, in the horizontal page flow, is the zoom at
    /// which the whole page fits the view: never out of reach (PAG-09).
    pub fn zoom_limits(&self, page_width: f64, whole_page: Option<f64>) -> (f64, f64) {
        if self.whiteboard {
            WHITEBOARD_ZOOM
        } else {
            let min = NOTEBOOK_ZOOM.0 * page_width;
            (
                whole_page.map_or(min, |w| min.min(w)),
                NOTEBOOK_ZOOM.1 * page_width,
            )
        }
    }

    /// How many fingers a double tap takes: one, or two when one finger
    /// draws.
    pub fn double_tap_fingers(&self) -> u32 {
        if self.settings.finger_drawing { 2 } else { 1 }
    }

    /// Whether finger scrolling and zooming must wait at `now_ms`: the pen
    /// writes or just lifted, a palm rests or a finger is held.
    pub fn scroll_blocked(&self, now_ms: f64) -> bool {
        self.pen.is_some()
            || self.just_lifted(now_ms)
            || self.down.iter().any(|d| {
                matches!(
                    d.meaning,
                    Meaning::Palm | Meaning::HeldFinger | Meaning::LongPress
                )
            })
    }

    /// Hold to shape (PEN-18): how long from `now_ms` until the drawing
    /// stroke in progress has rested at its end long enough to become a
    /// shape; zero when it has. `None` when nothing can: hold to shape is
    /// off, or no drawing stroke is down (a scroll never becomes a shape).
    /// A stroke that has not gone anywhere yet waits a whole delay more.
    pub fn shape_hold_in(&self, now_ms: f64) -> Option<f64> {
        let delay = self.settings.hold_to_shape.delay_ms()?;
        let d = self
            .down
            .iter()
            .find(|d| d.meaning == Meaning::DrawingStroke)?;
        if !d.travelled {
            return Some(delay);
        }
        Some((d.rest_ms + delay - now_ms).max(0.0))
    }

    /// Whether a finger has rested still long enough at `now_ms` to be a
    /// long press: one finger on its own, at most [`MOVE_LIMIT_PT`] from
    /// where it landed, for [`LONG_PRESS_MS`], resting now (not moved more
    /// than [`STILL_SLOP_PT`] in the last [`STILL_MS`], so a scroll that
    /// starts slowly is not one, #247), with the pen neither writing nor
    /// just lifted, outside read mode. That finger becomes the long press.
    pub fn long_press(&mut self, now_ms: f64) -> bool {
        if self.settings.read_mode || self.pen.is_some() || self.just_lifted(now_ms) {
            return false;
        }
        let fingers: Vec<usize> = (0..self.down.len())
            .filter(|&i| {
                self.down[i].pointer == Pointer::Finger && self.down[i].meaning != Meaning::Palm
            })
            .collect();
        let [i] = fingers[..] else {
            return false;
        };
        let d = &mut self.down[i];
        let still = !d.crowded && !d.travelled && d.farthest <= MOVE_LIMIT_PT && d.resting(now_ms);
        if still
            && matches!(d.meaning, Meaning::Scroll | Meaning::DrawingStroke)
            && now_ms - d.start_ms >= LONG_PRESS_MS
        {
            d.meaning = Meaning::LongPress;
            true
        } else {
            false
        }
    }

    /// Forgets the touches that are down (the page lost its touches).
    pub fn reset(&mut self) {
        // A gesture whose lift was missed ends here, so it is not merged
        // with the next one.
        if let Some(recorder) = &mut self.recorder {
            recorder.flush();
        }
        self.down.clear();
        self.pen = None;
    }

    /// The held finger lets go at `t_ms` without lifting (a tap on its chip,
    /// or the app found its touch gone): the pen goes back to its normal
    /// behavior, and until it lifts that finger counts as a palm, as one that
    /// moved away does. True when there was one.
    pub fn let_go_held_finger(&mut self, t_ms: f64) -> bool {
        let Some(d) = self
            .down
            .iter_mut()
            .find(|d| d.meaning == Meaning::HeldFinger)
        else {
            return false;
        };
        d.meaning = Meaning::Palm;
        self.palm_ms = Some(t_ms);
        true
    }

    /// The ids of the touches that are down, for the app to check against
    /// the touches it still has: one whose end never came is cancelled.
    pub fn down_ids(&self) -> Vec<u64> {
        self.down.iter().map(|d| d.id).collect()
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

    /// The page in these recordings has one object, a table, at 1000..1200.
    fn on_object((x, y): P) -> bool {
        (1000.0..1200.0).contains(&x) && (1000.0..1200.0).contains(&y)
    }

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
                    on_object: on_object((x, y)),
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
    fn a_cancelled_touch_ends_like_a_lift() {
        // Pen T4: the system takes a touch away (Android ACTION_CANCEL or
        // FLAG_CANCELED, UIKit's touchesCancelled). The cancel still says
        // what the touch was, so the app drops that wet stroke rather than
        // keeping it, and the page is free again as after a lift.
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (1, PEN, Move, 140.0, 100.0, None, 16.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 20.0),
                (1, PEN, Phase::Cancel, 140.0, 100.0, None, 30.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H};
        assert_eq!(meanings, [D, D, H, D]);
        assert!(model.held_finger().is_some(), "the finger still rests");
        let finger = play(
            &mut model,
            &[(2, FINGER, Phase::Cancel, 400.0, 600.0, Some(12.0), 40.0)],
        );
        assert_eq!(finger, [H]);
        assert_eq!(model.held_finger(), None);
        assert!(!model.scroll_blocked(40.0 + PEN_GUARD_MS + 1.0));
        // The next pen touch is a stroke of its own.
        let next = play(&mut model, &[(3, PEN, Down, 100.0, 140.0, None, 400.0)]);
        assert_eq!(next, [D]);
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
    fn a_finger_resting_right_after_a_pen_stroke_is_a_palm_not_a_held_finger() {
        // #336: the emulator tests ShapeFingerTest and StraightLineFingerTest
        // draw a plain stroke, then at once rest a finger and land the pen.
        // Their event times are the test's own: the plain stroke lifts at
        // its `down + 180` (or + 260), and the next `down` is the clock
        // when the test gets there. On a fast emulator that is within
        // PEN_GUARD_MS of the lift, so the finger is the side of the hand
        // coming down (a palm) and never becomes the held finger, as the
        // touch rules say. The same finger later than the guard is held.
        let finger_after = |gap: f64| {
            let mut model = TouchModel::new();
            let lift = 180.0;
            play(
                &mut model,
                &[
                    (1, PEN, Down, 300.0, 200.0, None, 0.0),
                    (1, PEN, Move, 500.0, 260.0, None, 160.0),
                    (1, PEN, Up, 500.0, 260.0, None, lift),
                    (2, FINGER, Down, 400.0, 600.0, Some(1.0), lift + gap),
                    (2, FINGER, Move, 400.0, 600.0, Some(1.0), lift + gap + 40.0),
                    (3, PEN, Down, 300.0, 200.0, None, lift + gap + 80.0),
                    (3, PEN, Move, 320.0, 210.0, None, lift + gap + 88.0),
                ],
            );
            model.held_finger()
        };
        assert_eq!(
            finger_after(PEN_GUARD_MS - 100.0),
            None,
            "inside the guard: a palm"
        );
        assert_eq!(finger_after(PEN_GUARD_MS + 100.0), Some((400.0, 600.0)));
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

    #[test]
    fn two_fingers_undo_and_three_redo_but_not_while_the_pen_writes() {
        let mut model = TouchModel::new();
        assert_eq!(model.tap(2, 1, 0.0, 0.0), TapAction::Undo);
        assert_eq!(model.tap(3, 1, 10.0, 10.0), TapAction::Redo);
        play(&mut model, &[(1, PEN, Down, 100.0, 100.0, None, 100.0)]);
        // The hand taps the glass while the pen writes.
        assert_eq!(model.tap(2, 1, 150.0, 150.0), TapAction::Nothing);
        assert_eq!(model.tap(3, 1, 160.0, 160.0), TapAction::Nothing);
        play(&mut model, &[(1, PEN, Up, 200.0, 100.0, None, 400.0)]);
        assert_eq!(
            model.tap(2, 1, 400.0 + PEN_GUARD_MS - 1.0, 400.0 + PEN_GUARD_MS - 1.0),
            TapAction::Nothing
        );
        assert_eq!(
            model.tap(2, 1, 400.0 + PEN_GUARD_MS + 1.0, 400.0 + PEN_GUARD_MS + 1.0),
            TapAction::Undo
        );
    }

    #[test]
    fn the_tap_switches_turn_undo_and_redo_off() {
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            undo_tap: false,
            ..TouchSettings::default()
        });
        assert_eq!(model.tap(2, 1, 0.0, 0.0), TapAction::Nothing);
        assert_eq!(model.tap(3, 1, 0.0, 0.0), TapAction::Redo);
        model.set_settings(TouchSettings {
            redo_tap: false,
            ..TouchSettings::default()
        });
        assert_eq!(model.tap(2, 1, 0.0, 0.0), TapAction::Undo);
        assert_eq!(model.tap(3, 1, 0.0, 0.0), TapAction::Nothing);
    }

    #[test]
    fn the_double_tap_finger_count_follows_finger_drawing() {
        let mut model = TouchModel::new();
        assert_eq!(model.double_tap_fingers(), 1);
        assert_eq!(model.tap(1, 2, 0.0, 0.0), TapAction::SwitchZoom);
        assert_eq!(model.tap(2, 2, 0.0, 0.0), TapAction::Nothing);
        model.set_settings(TouchSettings {
            finger_drawing: true,
            ..TouchSettings::default()
        });
        assert_eq!(model.double_tap_fingers(), 2);
        assert_eq!(model.tap(2, 2, 0.0, 0.0), TapAction::SwitchZoom);
        assert_eq!(model.tap(1, 2, 0.0, 0.0), TapAction::Nothing);
        // Not while the pen writes.
        play(&mut model, &[(1, PEN, Down, 100.0, 100.0, None, 10.0)]);
        assert_eq!(model.tap(2, 2, 20.0, 20.0), TapAction::Nothing);
    }

    #[test]
    fn on_a_whiteboard_a_double_tap_fits_everything() {
        let mut model = TouchModel::new();
        model.set_whiteboard(true);
        assert_eq!(model.tap(1, 2, 0.0, 0.0), TapAction::FitEverything);
        assert_eq!(model.tap(2, 1, 0.0, 0.0), TapAction::Undo);
    }

    #[test]
    fn a_double_tap_switches_between_page_width_and_the_zoom_before() {
        let mut model = TouchModel::new();
        // At page width with nothing before, it stays.
        assert_eq!(model.switch_zoom(1.0, 1.0), 1.0);
        // Zoomed in: to page width, then back.
        assert_eq!(model.switch_zoom(2.5, 1.0), 1.0);
        assert_eq!(model.switch_zoom(1.0, 1.0), 2.5);
        assert_eq!(model.switch_zoom(2.5, 1.0), 1.0);
        // Almost page width counts as page width.
        assert_eq!(model.switch_zoom(1.005, 1.0), 2.5);
        // Zoomed out, the same.
        assert_eq!(model.switch_zoom(0.6, 1.0), 1.0);
        assert_eq!(model.switch_zoom(1.0, 1.0), 0.6);
    }

    #[test]
    fn the_previous_zoom_belongs_to_one_page_width() {
        let mut model = TouchModel::new();
        assert_eq!(model.switch_zoom(2.5, 1.0), 1.0);
        // Another page size: its page width, not the old zoom.
        assert_eq!(model.switch_zoom(0.8, 0.8), 0.8);
        assert_eq!(model.switch_zoom(2.0, 0.8), 0.8);
        assert_eq!(model.switch_zoom(0.8, 0.8), 2.0);
    }

    #[test]
    fn a_tap_with_a_palm_or_during_a_stroke_is_ignored() {
        let mut model = TouchModel::new();
        // Two fingers tap while the pen writes: a held finger and a palm.
        play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 100.0),
                (3, FINGER, Down, 450.0, 600.0, Some(12.0), 105.0),
                (1, PEN, Up, 200.0, 100.0, None, 150.0),
                (2, FINGER, Up, 400.0, 600.0, Some(12.0), 500.0),
                (3, FINGER, Up, 450.0, 600.0, Some(12.0), 505.0),
            ],
        );
        // It ends well after the guard, but began while the pen wrote.
        assert_eq!(model.tap(2, 1, 100.0, 505.0), TapAction::Nothing);

        // A palm and a finger tap together.
        play(
            &mut model,
            &[
                (4, FINGER, Down, 400.0, 600.0, Some(50.0), 2000.0),
                (5, FINGER, Down, 450.0, 600.0, Some(12.0), 2010.0),
                (4, FINGER, Up, 400.0, 600.0, Some(50.0), 2100.0),
                (5, FINGER, Up, 450.0, 600.0, Some(12.0), 2110.0),
            ],
        );
        assert_eq!(model.tap(2, 1, 2000.0, 2110.0), TapAction::Nothing);

        // The first tap of a double tap came just after the pen.
        play(
            &mut model,
            &[
                (6, PEN, Down, 100.0, 100.0, None, 3000.0),
                (6, PEN, Up, 200.0, 100.0, None, 3100.0),
            ],
        );
        assert_eq!(model.tap(1, 2, 3200.0, 3600.0), TapAction::Nothing);

        // Two clean fingers well after the pen: an undo tap.
        play(
            &mut model,
            &[
                (7, FINGER, Down, 400.0, 600.0, Some(12.0), 5000.0),
                (8, FINGER, Down, 450.0, 600.0, Some(12.0), 5010.0),
                (7, FINGER, Up, 400.0, 600.0, Some(12.0), 5100.0),
                (8, FINGER, Up, 450.0, 600.0, Some(12.0), 5110.0),
            ],
        );
        assert_eq!(model.tap(2, 1, 5000.0, 5110.0), TapAction::Undo);
    }

    #[test]
    fn a_finger_tap_on_an_object_is_an_object_tap() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 1050.0, 1050.0, Some(12.0), 0.0),
                (1, FINGER, Move, 1053.0, 1052.0, Some(12.0), 40.0),
                (1, FINGER, Up, 1054.0, 1052.0, Some(12.0), 90.0),
            ],
        );
        use Meaning::{ObjectTap, Scroll};
        assert_eq!(meanings, [Scroll, Scroll, ObjectTap]);
    }

    #[test]
    fn a_finger_drag_on_an_object_still_scrolls() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 1050.0, 1050.0, Some(12.0), 0.0),
                (1, FINGER, Move, 1050.0, 1020.0, Some(12.0), 30.0),
                (1, FINGER, Up, 1050.0, 1049.0, Some(12.0), 60.0),
            ],
        );
        assert!(
            meanings.iter().all(|m| *m == Meaning::Scroll),
            "{meanings:?}"
        );
    }

    #[test]
    fn a_slow_press_or_a_tap_beside_objects_is_no_object_tap() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 1050.0, 1050.0, Some(12.0), 0.0),
                (
                    1,
                    FINGER,
                    Up,
                    1050.0,
                    1050.0,
                    Some(12.0),
                    FINGER_TAP_MS + 100.0,
                ),
                (2, FINGER, Down, 900.0, 900.0, Some(12.0), 1000.0),
                (2, FINGER, Up, 900.0, 900.0, Some(12.0), 1050.0),
            ],
        );
        assert!(
            meanings.iter().all(|m| *m == Meaning::Scroll),
            "{meanings:?}"
        );
    }

    #[test]
    fn a_pen_tap_on_an_object_is_an_object_tap_and_a_dash_is_a_stroke() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 1050.0, 1050.0, None, 0.0),
                (1, PEN, Move, 1051.0, 1050.0, None, 20.0),
                (1, PEN, Up, 1051.0, 1051.0, None, 60.0),
                (2, PEN, Down, 1050.0, 1100.0, None, 1000.0),
                (2, PEN, Move, 1058.0, 1100.0, None, 1020.0),
                (2, PEN, Up, 1058.0, 1100.0, None, 1040.0),
            ],
        );
        use Meaning::{DrawingStroke as D, ObjectTap};
        assert_eq!(meanings, [D, D, ObjectTap, D, D, D]);
    }

    #[test]
    fn with_finger_drawing_a_finger_tap_on_an_object_is_an_object_tap() {
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            finger_drawing: true,
            ..TouchSettings::default()
        });
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 1050.0, 1050.0, Some(12.0), 0.0),
                (1, FINGER, Up, 1052.0, 1050.0, Some(12.0), 80.0),
            ],
        );
        assert_eq!(meanings, [Meaning::DrawingStroke, Meaning::ObjectTap]);
    }

    #[test]
    fn two_fingers_tapping_an_object_is_no_object_tap() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 1050.0, 1050.0, Some(12.0), 0.0),
                (2, FINGER, Down, 1100.0, 1050.0, Some(12.0), 10.0),
                (1, FINGER, Up, 1050.0, 1050.0, Some(12.0), 80.0),
                (2, FINGER, Up, 1100.0, 1050.0, Some(12.0), 90.0),
            ],
        );
        assert!(!meanings.contains(&Meaning::ObjectTap), "{meanings:?}");
    }

    #[test]
    fn a_pen_tap_with_a_palm_resting_is_still_an_object_tap() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 1300.0, 1300.0, Some(48.0), 0.0),
                (2, PEN, Down, 1050.0, 1050.0, None, 500.0),
                (2, PEN, Up, 1050.0, 1050.0, None, 560.0),
            ],
        );
        use Meaning::{DrawingStroke as D, ObjectTap, Palm};
        assert_eq!(meanings, [Palm, D, ObjectTap]);
    }

    #[test]
    fn nothing_is_tapped_while_the_pen_writes() {
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 1050.0, 1050.0, Some(12.0), 20.0),
                (2, FINGER, Up, 1050.0, 1050.0, Some(12.0), 60.0),
                (3, FINGER, Down, 1100.0, 1100.0, Some(12.0), 70.0),
                (3, FINGER, Up, 1100.0, 1100.0, Some(12.0), 90.0),
                (1, PEN, Up, 200.0, 100.0, None, 120.0),
            ],
        );
        assert!(!meanings.contains(&Meaning::ObjectTap), "{meanings:?}");
    }

    #[test]
    fn in_read_mode_the_pen_scrolls_and_taps_objects() {
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            read_mode: true,
            finger_drawing: true,
            ..TouchSettings::default()
        });
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 300.0, 500.0, None, 0.0),
                (1, PEN, Move, 300.0, 400.0, None, 16.0),
                (1, PEN, Up, 300.0, 300.0, None, 32.0),
                (2, PEN, Down, 1050.0, 1050.0, None, 100.0),
                (2, PEN, Up, 1050.0, 1050.0, None, 140.0),
                // Nothing waits for the pen: a finger right after it scrolls.
                (3, FINGER, Down, 300.0, 500.0, Some(12.0), 150.0),
            ],
        );
        use Meaning::{ObjectTap, Scroll};
        assert_eq!(
            meanings,
            [Scroll, Scroll, Scroll, Scroll, ObjectTap, Scroll]
        );
        assert!(!model.scroll_blocked(150.0));
    }

    #[test]
    fn zoom_stays_between_the_limits() {
        let mut model = TouchModel::new();
        // A notebook: 50 % to 400 % of page width.
        assert_eq!(model.zoom_limits(1.2, None), (0.6, 4.8));
        // In the horizontal page flow the whole page always fits (#199),
        // also when that is under half page width.
        assert_eq!(model.zoom_limits(1.2, Some(0.5)), (0.5, 4.8));
        assert_eq!(model.zoom_limits(1.2, Some(1.0)), (0.6, 4.8));
        // A whiteboard: 10 % to 800 %.
        model.set_whiteboard(true);
        assert_eq!(model.zoom_limits(1.2, None), (0.1, 8.0));
    }

    #[test]
    fn a_pinch_on_a_table_zooms_and_neither_writes_taps_nor_opens_a_menu() {
        // #181: two fingers land on a table and pinch, quickly: both scroll (the app zooms),
        // neither is ink, an object tap or a long press, and the gesture is no tap.
        for finger_drawing in [false, true] {
            let mut model = TouchModel::new();
            model.set_settings(TouchSettings {
                finger_drawing,
                ..TouchSettings::default()
            });
            let meanings = play(
                &mut model,
                &[
                    (1, FINGER, Down, 1100.0, 1100.0, Some(12.0), 0.0),
                    (2, FINGER, Down, 1150.0, 1150.0, Some(12.0), 15.0),
                    (1, FINGER, Move, 1080.0, 1080.0, Some(12.0), 60.0),
                    (2, FINGER, Move, 1170.0, 1170.0, Some(12.0), 60.0),
                ],
            );
            // The second finger is never a stroke; with finger drawing the first one starts as
            // one, and the app turns it into the pinch when the second lands.
            assert_eq!(meanings[1], Meaning::Scroll, "{meanings:?}");
            assert_eq!(meanings[3], Meaning::Scroll, "{meanings:?}");
            assert!(!model.long_press(700.0), "a pinch became a long press");
            let lifted = play(
                &mut model,
                &[
                    (1, FINGER, Up, 1080.0, 1080.0, Some(12.0), 120.0),
                    (2, FINGER, Up, 1170.0, 1170.0, Some(12.0), 125.0),
                ],
            );
            assert!(
                !lifted.contains(&Meaning::ObjectTap),
                "a pinch tapped the table: {lifted:?}"
            );
            assert_eq!(model.held_finger(), None);
        }
    }

    #[test]
    fn a_palm_sized_contact_never_joins_a_scroll_or_pinch() {
        let mut model = TouchModel::new();
        assert!(model.is_palm_sized(45.0));
        assert!(!model.is_palm_sized(20.0));
        model.set_settings(TouchSettings {
            palm_radius_pt: 52.0,
            ..TouchSettings::default()
        });
        assert!(!model.is_palm_sized(45.0));
    }

    #[test]
    fn a_still_finger_becomes_a_long_press_that_neither_scrolls_nor_taps() {
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, FINGER, Down, 1050.0, 1050.0, Some(12.0), 0.0),
                (1, FINGER, Move, 1053.0, 1051.0, Some(12.0), 200.0),
            ],
        );
        assert!(!model.long_press(LONG_PRESS_MS - 1.0));
        assert!(model.long_press(LONG_PRESS_MS + 10.0));
        assert!(model.scroll_blocked(LONG_PRESS_MS + 20.0));
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Move, 1053.0, 900.0, Some(12.0), 700.0),
                (1, FINGER, Up, 1053.0, 900.0, Some(12.0), 720.0),
            ],
        );
        assert_eq!(meanings, [Meaning::LongPress, Meaning::LongPress]);
        assert!(!model.scroll_blocked(800.0));
    }

    /// #247: a finger that creeps from `(x, y)` at `pt_per_50ms` from
    /// `from_ms` to `to_ms`, asking for a long press after each move as the
    /// apps do (every 60 ms or so from 500 ms). Returns the meanings and
    /// whether a long press was ever given.
    fn creep(
        model: &mut TouchModel,
        (x, y): P,
        pt_per_50ms: f64,
        from_ms: f64,
        to_ms: f64,
    ) -> (Vec<Meaning>, bool) {
        let mut meanings = Vec::new();
        let mut pressed = false;
        let mut t = from_ms;
        let mut dy = 0.0;
        while t + 50.0 <= to_ms {
            t += 50.0;
            dy += pt_per_50ms;
            meanings.extend(play(model, &[(1, FINGER, Move, x, y - dy, Some(12.0), t)]));
            if t >= LONG_PRESS_MS {
                pressed |= model.long_press(t + 5.0);
            }
        }
        (meanings, pressed)
    }

    #[test]
    fn a_slow_start_scrolls_and_never_becomes_a_long_press() {
        // #247: a scroll that starts slowly (15 pt/s, so under the move
        // limit at 500 ms) on a table is a scroll: no menu, no cell opened.
        let mut model = TouchModel::new();
        let start = (1100.0, 1150.0);
        let mut meanings = play(
            &mut model,
            &[(1, FINGER, Down, start.0, start.1, Some(12.0), 0.0)],
        );
        let (moves, pressed) = creep(&mut model, start, 0.75, 0.0, 900.0);
        meanings.extend(moves);
        assert!(!pressed, "a slow start became a long press");
        meanings.extend(play(
            &mut model,
            &[
                (
                    1,
                    FINGER,
                    Move,
                    start.0,
                    start.1 - 120.0,
                    Some(12.0),
                    1000.0,
                ),
                (1, FINGER, Up, start.0, start.1 - 120.0, Some(12.0), 1020.0),
            ],
        ));
        assert!(
            meanings.iter().all(|m| *m == Meaning::Scroll),
            "{meanings:?}"
        );
    }

    #[test]
    fn a_slight_hold_then_a_scroll_is_a_scroll() {
        // #247: the finger rests a moment (less than a long press, with a
        // little tremor), then scrolls, at a normal speed or slowly.
        for speed in [10.0, 0.75] {
            let mut model = TouchModel::new();
            let start = (1100.0, 1150.0);
            let mut meanings = play(
                &mut model,
                &[
                    (1, FINGER, Down, start.0, start.1, Some(12.0), 0.0),
                    (1, FINGER, Move, start.0 + 0.5, start.1, Some(12.0), 120.0),
                    (1, FINGER, Move, start.0, start.1 + 0.5, Some(12.0), 250.0),
                ],
            );
            let (moves, pressed) = creep(&mut model, start, speed, 300.0, 1100.0);
            meanings.extend(moves);
            assert!(
                !pressed,
                "a slight hold then {speed} pt/50 ms became a long press"
            );
            meanings.extend(play(
                &mut model,
                &[(1, FINGER, Up, start.0, start.1 - 150.0, Some(12.0), 1150.0)],
            ));
            assert!(
                meanings.iter().all(|m| *m == Meaning::Scroll),
                "{speed}: {meanings:?}"
            );
        }
    }

    #[test]
    fn a_finger_starting_to_scroll_is_not_held_when_the_pen_lands() {
        // #247: the finger is on its way (slowly, not yet past the move
        // limit) when the pen touches down: it stays a scroll, so the pen's
        // stroke gets no second behavior (no Straight line chip).
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[(1, FINGER, Down, 400.0, 600.0, Some(12.0), 0.0)],
        );
        let (moves, _) = creep(&mut model, (400.0, 600.0), 1.25, 0.0, 200.0);
        assert!(moves.iter().all(|m| *m == Meaning::Scroll));
        let meanings = play(
            &mut model,
            &[
                (2, PEN, Down, 100.0, 100.0, None, 205.0),
                (1, FINGER, Move, 400.0, 594.0, Some(12.0), 215.0),
            ],
        );
        use Meaning::{DrawingStroke as D, Scroll};
        assert_eq!(meanings, [D, Scroll]);
        assert_eq!(model.held_finger(), None);
    }

    #[test]
    fn a_long_press_with_finger_drawing_is_no_stroke() {
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            finger_drawing: true,
            ..TouchSettings::default()
        });
        play(
            &mut model,
            &[(1, FINGER, Down, 300.0, 300.0, Some(12.0), 0.0)],
        );
        assert!(model.long_press(600.0));
        let meanings = play(
            &mut model,
            &[(1, FINGER, Up, 300.0, 300.0, Some(12.0), 650.0)],
        );
        assert_eq!(meanings, [Meaning::LongPress]);
    }

    #[test]
    fn no_long_press_after_a_move_with_two_fingers_or_with_the_pen() {
        // It moved.
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, FINGER, Down, 300.0, 300.0, Some(12.0), 0.0),
                (1, FINGER, Move, 300.0, 330.0, Some(12.0), 100.0),
                (1, FINGER, Move, 300.0, 300.0, Some(12.0), 200.0),
            ],
        );
        assert!(!model.long_press(800.0));
        // Two fingers.
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, FINGER, Down, 300.0, 300.0, Some(12.0), 0.0),
                (2, FINGER, Down, 400.0, 300.0, Some(12.0), 10.0),
            ],
        );
        assert!(!model.long_press(800.0));
        // A finger resting while the pen writes is the held finger.
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 400.0, 300.0, Some(12.0), 10.0),
            ],
        );
        assert!(!model.long_press(800.0));
        // Read mode has no menu.
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            read_mode: true,
            ..TouchSettings::default()
        });
        play(
            &mut model,
            &[(1, FINGER, Down, 300.0, 300.0, Some(12.0), 0.0)],
        );
        assert!(!model.long_press(800.0));
    }

    #[test]
    fn the_palm_size_sets_how_large_a_palm_is() {
        assert_eq!(PalmSize::default().radius_pt(), PALM_RADIUS_PT);
        assert!(PalmSize::Small.radius_pt() < PALM_RADIUS_PT);
        assert!(PalmSize::Large.radius_pt() > PALM_RADIUS_PT);
        let contact = Some(45.0);
        for (size, palm) in [
            (PalmSize::Small, true),
            (PalmSize::Medium, true),
            (PalmSize::Large, false),
        ] {
            let mut model = TouchModel::new();
            model.set_settings(TouchSettings {
                palm_radius_pt: size.radius_pt(),
                ..TouchSettings::default()
            });
            let meanings = play(&mut model, &[(1, FINGER, Down, 300.0, 300.0, contact, 0.0)]);
            assert_eq!(meanings[0] == Meaning::Palm, palm, "{size:?}");
        }
    }

    #[test]
    fn a_drawing_stroke_that_rests_becomes_a_shape_after_the_hold_time() {
        for (hold, delay) in [(HoldToShape::Short, 500.0), (HoldToShape::Long, 1000.0)] {
            let mut model = TouchModel::new();
            model.set_settings(TouchSettings {
                hold_to_shape: hold,
                ..TouchSettings::default()
            });
            play(
                &mut model,
                &[
                    (1, PEN, Down, 100.0, 100.0, None, 0.0),
                    (1, PEN, Move, 160.0, 120.0, None, 100.0),
                    (1, PEN, Move, 200.0, 140.0, None, 200.0),
                    // The end wobbles but rests.
                    (1, PEN, Move, 201.0, 141.0, None, 300.0),
                ],
            );
            assert_eq!(
                model.shape_hold_in(250.0),
                Some(200.0 + delay - 250.0),
                "{hold:?}"
            );
            assert_eq!(
                model.shape_hold_in(200.0 + delay - 1.0),
                Some(1.0),
                "{hold:?}"
            );
            assert_eq!(model.shape_hold_in(200.0 + delay), Some(0.0), "{hold:?}");
            // Moving on starts the wait again.
            play(&mut model, &[(1, PEN, Move, 260.0, 160.0, None, 2000.0)]);
            assert_eq!(model.shape_hold_in(2000.0), Some(delay), "{hold:?}");
        }
    }

    #[test]
    fn hold_to_shape_off_and_a_resting_dot_make_no_shape() {
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            hold_to_shape: HoldToShape::Off,
            ..TouchSettings::default()
        });
        play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (1, PEN, Move, 200.0, 140.0, None, 100.0),
            ],
        );
        assert_eq!(model.shape_hold_in(5000.0), None);
        // A pen resting where it landed has drawn nothing to shape yet.
        let mut model = TouchModel::new();
        play(&mut model, &[(1, PEN, Down, 100.0, 100.0, None, 0.0)]);
        assert_eq!(model.shape_hold_in(5000.0), Some(500.0));
    }

    #[test]
    fn a_scroll_that_pauses_never_becomes_a_shape() {
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, FINGER, Down, 300.0, 500.0, Some(12.0), 0.0),
                (1, FINGER, Move, 300.0, 400.0, Some(12.0), 100.0),
                // The finger pauses.
                (1, FINGER, Move, 300.0, 399.0, Some(12.0), 1500.0),
            ],
        );
        assert_eq!(model.shape_hold_in(3000.0), None);
        // A drawing finger does become one.
        let mut model = TouchModel::new();
        model.set_settings(TouchSettings {
            finger_drawing: true,
            ..TouchSettings::default()
        });
        play(
            &mut model,
            &[
                (1, FINGER, Down, 300.0, 500.0, Some(12.0), 0.0),
                (1, FINGER, Move, 300.0, 400.0, Some(12.0), 100.0),
            ],
        );
        assert_eq!(model.shape_hold_in(600.0), Some(0.0));
    }

    #[test]
    fn whether_a_touch_landing_now_would_draw() {
        let mut model = TouchModel::new();
        assert!(model.would_draw(PEN, None, 0.0));
        assert!(!model.would_draw(FINGER, Some(12.0), 0.0));
        model.set_settings(TouchSettings {
            finger_drawing: true,
            ..TouchSettings::default()
        });
        assert!(model.would_draw(FINGER, Some(12.0), 0.0));
        assert!(!model.would_draw(FINGER, Some(50.0), 0.0), "a palm");
        // While the pen writes a finger never draws; asking changes nothing.
        play(&mut model, &[(1, PEN, Down, 100.0, 100.0, None, 10.0)]);
        assert!(!model.would_draw(FINGER, Some(12.0), 20.0));
        assert_eq!(model.held_finger(), None);
        model.set_settings(TouchSettings {
            read_mode: true,
            ..TouchSettings::default()
        });
        assert!(
            !model.would_draw(PEN, None, 30.0),
            "the pen scrolls in read mode"
        );
    }

    fn with_hand(hand: Hand) -> TouchModel {
        let mut model = TouchModel::new();
        model.set_writing_hand(Some(hand));
        model
    }

    #[test]
    fn the_writing_hands_palm_landing_while_the_pen_writes_is_never_the_held_finger() {
        // PEN-31: a right hand writes and its palm comes down with a small
        // contact (the side of the hand), to the right of the pen. It was
        // the held finger: "Straight line" showed and every stroke came out
        // straight. A finger of the other hand, left of the pen, still is.
        let mut model = with_hand(Hand::Right);
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 300.0, 300.0, None, 0.0),
                (1, PEN, Move, 320.0, 302.0, None, 8.0),
                (2, FINGER, Down, 420.0, 420.0, Some(18.0), 20.0),
                (1, PEN, Move, 340.0, 304.0, None, 40.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Palm};
        assert_eq!(meanings, [D, D, Palm, D]);
        assert_eq!(model.held_finger(), None);
        let other = play(
            &mut model,
            &[(3, FINGER, Down, 80.0, 500.0, Some(12.0), 60.0)],
        );
        assert_eq!(other, [H]);
        assert_eq!(model.held_finger(), Some((80.0, 500.0)));
    }

    #[test]
    fn a_palm_resting_when_the_pen_lands_is_a_palm_on_the_writing_hands_side() {
        // The hand rests first, then the pen lands to its left: the resting
        // contact was that hand, not a finger waiting for the pen.
        let mut model = with_hand(Hand::Right);
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 420.0, 420.0, Some(20.0), 0.0),
                (1, FINGER, Move, 421.0, 420.0, Some(20.0), 300.0),
                (2, PEN, Down, 300.0, 300.0, None, 600.0),
                (1, FINGER, Move, 421.0, 421.0, Some(20.0), 610.0),
                (2, PEN, Move, 340.0, 300.0, None, 620.0),
            ],
        );
        use Meaning::{DrawingStroke as D, Palm, Scroll};
        assert_eq!(meanings, [Scroll, Scroll, D, Palm, D]);
        assert_eq!(model.held_finger(), None);
    }

    #[test]
    fn a_left_hand_mirrors_the_side() {
        let mut model = with_hand(Hand::Left);
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 300.0, 300.0, None, 0.0),
                (2, FINGER, Down, 180.0, 420.0, Some(18.0), 20.0),
                (3, FINGER, Down, 600.0, 420.0, Some(12.0), 30.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Palm};
        assert_eq!(meanings, [D, Palm, H]);
        assert_eq!(model.held_finger(), Some((600.0, 420.0)));
    }

    #[test]
    fn without_a_writing_hand_the_palm_area_is_on_both_sides() {
        // A left hand that never said so: its palm, left of the pen and
        // below it, is a palm; a finger far from the pen still holds.
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 500.0, 300.0, None, 0.0),
                (2, FINGER, Down, 380.0, 400.0, Some(18.0), 20.0),
                (3, FINGER, Down, 620.0, 420.0, Some(14.0), 25.0),
                (4, FINGER, Down, 100.0, 600.0, Some(12.0), 30.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Palm};
        assert_eq!(meanings, [D, Palm, Palm, H]);
        assert_eq!(model.held_finger(), Some((100.0, 600.0)));
    }

    #[test]
    fn without_a_writing_hand_a_finger_level_with_the_pen_still_holds() {
        // On a phone no finger can stay far from the pen. A palm rests below
        // the tip, so a finger beside it is the other hand's.
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 49.0, 320.0, Some(4.0), 0.0),
                (2, PEN, Down, 156.0, 320.0, None, 80.0),
                (1, FINGER, Move, 49.0, 320.0, Some(4.0), 90.0),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Scroll};
        assert_eq!(meanings, [Scroll, D, H]);
    }

    #[test]
    fn without_a_writing_hand_a_phone_has_room_for_a_held_finger() {
        // The pen in the middle of a phone, a finger near its lower right edge.
        let mut model = TouchModel::new();
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 205.0, 270.0, None, 0.0),
                (2, FINGER, Down, 350.0, 440.0, Some(4.0), 20.0),
            ],
        );
        assert_eq!(meanings, [Meaning::DrawingStroke, Meaning::HeldFinger]);
    }

    #[test]
    fn the_little_finger_just_past_the_tip_is_still_the_palm() {
        // A right hand curls its little finger in just left of the tip.
        let mut model = with_hand(Hand::Right);
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 300.0, 300.0, None, 0.0),
                (2, FINGER, Down, 295.0, 380.0, Some(10.0), 20.0),
                (
                    3,
                    FINGER,
                    Down,
                    300.0 - PALM_SIDE_SLACK_PT - 40.0,
                    380.0,
                    Some(10.0),
                    25.0,
                ),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Palm};
        assert_eq!(
            meanings,
            [D, Palm, H],
            "past the slack it is the other hand"
        );
    }

    #[test]
    fn far_from_the_pen_a_finger_on_the_hands_side_still_holds() {
        // The pen near the left margin; the other hand holds a finger down to
        // the right, far from the pen: that is the held finger, not a palm.
        let mut model = with_hand(Hand::Right);
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 60.0, 300.0, None, 0.0),
                (2, FINGER, Down, 500.0, 350.0, Some(12.0), 20.0),
            ],
        );
        assert_eq!(meanings, [Meaning::DrawingStroke, Meaning::HeldFinger]);
    }

    #[test]
    fn a_hooked_grip_rests_a_little_above_the_pen() {
        // A hooked right hand rests above and right of the tip; much higher up
        // is no longer the palm area.
        let mut model = with_hand(Hand::Right);
        let meanings = play(
            &mut model,
            &[
                (1, PEN, Down, 300.0, 400.0, None, 0.0),
                (2, FINGER, Down, 380.0, 320.0, Some(16.0), 20.0),
                (
                    3,
                    FINGER,
                    Down,
                    360.0,
                    400.0 - PALM_ABOVE_PT - 60.0,
                    Some(12.0),
                    25.0,
                ),
            ],
        );
        use Meaning::{DrawingStroke as D, HeldFinger as H, Palm};
        assert_eq!(meanings, [D, Palm, H]);
    }

    #[test]
    fn a_pen_grazing_the_glass_during_a_scroll_never_freezes_it() {
        // #182: two fingers scroll; the pen touches down next to them. They
        // stay a scroll, so the scroll goes on once the pen lifts.
        let mut model = with_hand(Hand::Right);
        let meanings = play(
            &mut model,
            &[
                (1, FINGER, Down, 400.0, 500.0, Some(12.0), 0.0),
                (2, FINGER, Down, 460.0, 500.0, Some(12.0), 10.0),
                (1, FINGER, Move, 400.0, 470.0, Some(12.0), 40.0),
                (2, FINGER, Move, 460.0, 470.0, Some(12.0), 40.0),
                (1, FINGER, Move, 400.0, 440.0, Some(12.0), 70.0),
                (2, FINGER, Move, 460.0, 440.0, Some(12.0), 70.0),
                (3, PEN, Down, 380.0, 400.0, None, 80.0),
                (3, PEN, Up, 381.0, 400.0, None, 100.0),
                (1, FINGER, Move, 400.0, 410.0, Some(12.0), 110.0),
            ],
        );
        use Meaning::{DrawingStroke as D, Scroll};
        assert_eq!(
            meanings[..7],
            [Scroll, Scroll, Scroll, Scroll, Scroll, Scroll, D]
        );
        assert_eq!(meanings[8], Scroll);
        assert_eq!(model.held_finger(), None);
        assert!(
            !model.scroll_blocked(100.0 + PEN_GUARD_MS + 1.0),
            "the scroll froze after the pen lifted"
        );
    }

    #[test]
    fn a_held_finger_that_lets_go_is_a_palm_until_it_lifts() {
        // A tap on the chip turns the second behavior off: the pen draws as
        // usual again, and the resting finger still never scrolls.
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 20.0),
            ],
        );
        assert!(model.held_finger().is_some());
        assert!(model.let_go_held_finger(30.0));
        assert_eq!(model.held_finger(), None);
        assert!(!model.let_go_held_finger(31.0), "only once");
        let rest = play(
            &mut model,
            &[
                (2, FINGER, Move, 401.0, 600.0, Some(12.0), 40.0),
                (1, PEN, Up, 200.0, 100.0, None, 50.0),
                (2, FINGER, Move, 401.0, 700.0, Some(12.0), 1000.0),
            ],
        );
        use Meaning::{DrawingStroke as D, Palm};
        assert_eq!(rest, [Palm, D, Palm]);
        assert!(model.scroll_blocked(1000.0), "a resting palm still blocks");
        play(
            &mut model,
            &[(2, FINGER, Phase::Up, 401.0, 700.0, Some(12.0), 1100.0)],
        );
        assert!(!model.scroll_blocked(1100.0 + PEN_GUARD_MS + 1.0));
    }

    #[test]
    fn a_held_finger_whose_end_never_came_goes_when_the_app_cancels_it() {
        // PEN-31: the end of the held finger's touch never reached the page,
        // so it stayed down and every later stroke was straight until the
        // page closed. The app checks the core's touches against the ones it
        // still has and cancels the rest; nothing of it stays.
        let mut model = TouchModel::new();
        play(
            &mut model,
            &[
                (1, PEN, Down, 100.0, 100.0, None, 0.0),
                (2, FINGER, Down, 400.0, 600.0, Some(12.0), 20.0),
                (1, PEN, Up, 200.0, 100.0, None, 80.0),
            ],
        );
        assert!(model.held_finger().is_some(), "stuck: its end was lost");
        assert_eq!(model.down_ids(), [2]);
        // The next pen stroke: the app no longer has touch 2.
        for id in model.down_ids() {
            play(
                &mut model,
                &[(id, FINGER, Phase::Cancel, 400.0, 600.0, Some(12.0), 2000.0)],
            );
        }
        assert_eq!(model.held_finger(), None);
        assert!(model.down_ids().is_empty());
        let next = play(
            &mut model,
            &[
                (3, PEN, Down, 100.0, 200.0, None, 2010.0),
                (3, PEN, Move, 300.0, 260.0, None, 2030.0),
            ],
        );
        assert_eq!(next, [Meaning::DrawingStroke, Meaning::DrawingStroke]);
        assert_eq!(model.held_finger(), None);
    }
}
