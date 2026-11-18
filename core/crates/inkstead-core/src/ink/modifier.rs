// SPDX-License-Identifier: GPL-3.0-or-later

//! Finger modifiers while writing (PEN-31): one finger held still on the
//! page works like Shift on a keyboard and gives the pen a second
//! behavior until it lifts.
//!
//! The rule "which tool gets which second behavior" lives here, so the
//! iPad, Android and HarmonyOS apps agree. Whether a finger is a held
//! finger at all is decided by the touch model ([`crate::touch`]) on the
//! iPad; Android and HarmonyOS still ask [`ModifierTracker`] until they
//! move to the touch model too.
//!
//! Settings live in the synced `settings` document (SYN-10):
//! `gestures.fingerModifier` (JSON `true`/`false`, default `true`) and
//! `gestures.fingerModifier.<group>` (a JSON string from
//! [`Behavior::as_str`]) for the groups of [`ToolGroup`].

use super::InkPoint;

type P = (f64, f64);

/// Synced setting key of the main switch.
pub const ENABLED_KEY: &str = "gestures.fingerModifier";
/// A held finger that moves more than this (pt) becomes a normal gesture.
pub const MOVE_LIMIT_PT: f64 = 10.0;
/// Touches with a contact radius from this size (pt) are a palm (PEN-04).
pub const PALM_RADIUS_PT: f64 = 30.0;
/// Straight lines snap to steps of this many degrees.
pub const STRAIGHT_STEP_DEG: f64 = 15.0;

/// The tools that have a second behavior, one row each in Settings → Pen
/// and handwriting → Finger held.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum ToolGroup {
    Highlighter,
    /// Pen, pencil, calligraphy and the other writing pens.
    Pen,
    Eraser,
    Lasso,
    Shapes,
}

impl ToolGroup {
    /// In the order of the settings rows.
    pub const ALL: [ToolGroup; 5] = [
        ToolGroup::Highlighter,
        ToolGroup::Pen,
        ToolGroup::Eraser,
        ToolGroup::Lasso,
        ToolGroup::Shapes,
    ];

    pub fn as_str(self) -> &'static str {
        match self {
            ToolGroup::Highlighter => "highlighter",
            ToolGroup::Pen => "pen",
            ToolGroup::Eraser => "eraser",
            ToolGroup::Lasso => "lasso",
            ToolGroup::Shapes => "shapes",
        }
    }

    pub fn parse(name: &str) -> Option<Self> {
        ToolGroup::ALL.into_iter().find(|g| g.as_str() == name)
    }

    /// The group of a toolbar tool id (see `crate::display::TOOLBAR_TOOLS`).
    /// Tools without a second behavior (tape, text, laser, ...) give
    /// `None`.
    pub fn for_tool(tool: &str) -> Option<Self> {
        match tool {
            "highlighter" => Some(ToolGroup::Highlighter),
            "ballpoint" | "fountain" | "pencil" | "calligraphy" | "softpaint" | "brush" | "pen" => {
                Some(ToolGroup::Pen)
            }
            "eraser" => Some(ToolGroup::Eraser),
            "lasso" => Some(ToolGroup::Lasso),
            "shapes" => Some(ToolGroup::Shapes),
            _ => None,
        }
    }

    /// The synced setting key of this row.
    pub fn key(self) -> String {
        format!("{ENABLED_KEY}.{}", self.as_str())
    }

    /// What this tool can do with a held finger, the default first and
    /// Nothing last.
    pub fn choices(self) -> &'static [Behavior] {
        match self {
            ToolGroup::Highlighter => &[Behavior::Fill, Behavior::StraightLine, Behavior::Nothing],
            ToolGroup::Pen => &[Behavior::StraightLine, Behavior::Nothing],
            ToolGroup::Eraser => &[Behavior::OtherEraser, Behavior::Nothing],
            ToolGroup::Lasso => &[
                Behavior::AddToSelection,
                Behavior::RemoveFromSelection,
                Behavior::Nothing,
            ],
            ToolGroup::Shapes => &[
                Behavior::KeepProportions,
                Behavior::FromCenter,
                Behavior::Nothing,
            ],
        }
    }

    /// The default second behavior (the table in PEN-31).
    pub fn default_behavior(self) -> Behavior {
        self.choices()[0]
    }
}

/// A second behavior.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum Behavior {
    /// Fill within lines (PEN-32).
    Fill,
    /// A straight line from the pen-down point, snapping to 15° steps.
    StraightLine,
    /// The eraser mode that is not selected: whole stroke when precise is
    /// on, precise when whole stroke is on (PEN-10).
    OtherEraser,
    /// The lasso adds to the current selection.
    AddToSelection,
    /// The lasso takes away from the current selection.
    RemoveFromSelection,
    /// Shapes keep their proportions (circle, square).
    KeepProportions,
    /// Shapes grow from the pen-down point as their center.
    FromCenter,
    /// The finger does nothing.
    Nothing,
}

impl Behavior {
    pub fn as_str(self) -> &'static str {
        match self {
            Behavior::Fill => "fill",
            Behavior::StraightLine => "straightLine",
            Behavior::OtherEraser => "otherEraser",
            Behavior::AddToSelection => "addToSelection",
            Behavior::RemoveFromSelection => "removeFromSelection",
            Behavior::KeepProportions => "keepProportions",
            Behavior::FromCenter => "fromCenter",
            Behavior::Nothing => "nothing",
        }
    }

    pub fn parse(name: &str) -> Option<Self> {
        [
            Behavior::Fill,
            Behavior::StraightLine,
            Behavior::OtherEraser,
            Behavior::AddToSelection,
            Behavior::RemoveFromSelection,
            Behavior::KeepProportions,
            Behavior::FromCenter,
            Behavior::Nothing,
        ]
        .into_iter()
        .find(|b| b.as_str() == name)
    }

    /// When the finger lands mid-stroke, whether the whole stroke takes
    /// the behavior (a fill) rather than only the part from that point.
    pub fn applies_to_whole_stroke(self) -> bool {
        matches!(self, Behavior::Fill)
    }
}

/// The main switch and the behavior per tool group.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct FingerModifierSettings {
    pub enabled: bool,
    /// In the order of [`ToolGroup::ALL`].
    pub per_tool: [Behavior; 5],
}

impl Default for FingerModifierSettings {
    fn default() -> Self {
        FingerModifierSettings {
            enabled: true,
            per_tool: ToolGroup::ALL.map(ToolGroup::default_behavior),
        }
    }
}

impl FingerModifierSettings {
    fn slot(group: ToolGroup) -> usize {
        ToolGroup::ALL.iter().position(|g| *g == group).unwrap_or(0)
    }

    pub fn get(&self, group: ToolGroup) -> Behavior {
        self.per_tool[Self::slot(group)]
    }

    /// Sets a tool's behavior; one the tool can't do is ignored.
    pub fn set(&mut self, group: ToolGroup, behavior: Behavior) {
        if group.choices().contains(&behavior) {
            self.per_tool[Self::slot(group)] = behavior;
        }
    }

    /// Reads the settings from synced values (`value(key)` gives the JSON
    /// string of a key, or `None`). Missing or unusable values keep their
    /// default.
    pub fn from_values(value: impl Fn(&str) -> Option<String>) -> Self {
        let mut s = Self::default();
        if let Some(v) = value(ENABLED_KEY)
            && let Ok(serde_json::Value::Bool(b)) = serde_json::from_str(&v)
        {
            s.enabled = b;
        }
        for group in ToolGroup::ALL {
            if let Some(v) = value(&group.key())
                && let Ok(serde_json::Value::String(name)) = serde_json::from_str(&v)
                && let Some(b) = Behavior::parse(&name)
            {
                s.set(group, b);
            }
        }
        s
    }

    /// The synced values to write: `(key, JSON)`.
    pub fn to_values(&self) -> Vec<(String, String)> {
        let mut out = vec![(ENABLED_KEY.to_owned(), self.enabled.to_string())];
        for group in ToolGroup::ALL {
            out.push((
                group.key(),
                serde_json::Value::String(self.get(group).as_str().into()).to_string(),
            ));
        }
        out
    }
}

/// What else is going on that switches modifiers off.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ModifierContext {
    /// Fingers draw (PEN-04, Q-PEN-12): a finger can't be both the pen and
    /// the modifier.
    pub finger_drawing: bool,
    /// The page is in read mode (PAG-20).
    pub read_mode: bool,
}

/// The second behavior a held finger gives `tool` (a toolbar tool id) now.
pub fn behavior_for(
    settings: &FingerModifierSettings,
    tool: &str,
    ctx: ModifierContext,
) -> Behavior {
    if !settings.enabled || ctx.finger_drawing || ctx.read_mode {
        return Behavior::Nothing;
    }
    ToolGroup::for_tool(tool).map_or(Behavior::Nothing, |g| settings.get(g))
}

/// The end point of a straight line from `start` toward `end`, its angle
/// snapped to 15° steps and its length kept.
pub fn snap_straight(start: P, end: P) -> P {
    let (dx, dy) = (end.0 - start.0, end.1 - start.1);
    let len = dx.hypot(dy);
    if len == 0.0 || !len.is_finite() {
        return end;
    }
    let step = STRAIGHT_STEP_DEG.to_radians();
    let a = (dy.atan2(dx) / step).round() * step;
    let (s, c) = a.sin_cos();
    // Exact axes, so a horizontal line stays exactly horizontal.
    let snap = |v: f64| if v.abs() < 1e-12 { 0.0 } else { v };
    (start.0 + snap(c) * len, start.1 + snap(s) * len)
}

/// The straight part of a stroke once the straight-line behavior started
/// at sample `start` and the pen is now at `last` (T4 in
/// `docs/spec/tools/held-finger.md`): from `start` toward `last`, snapped
/// to 15° steps, length kept. With `step_pt` above 0 there is a sample
/// every `step_pt` along it (at least two), otherwise only the end. The
/// samples take the pen's pressure, tilt and roll from `last` (from
/// `start` where `last` has none) and times from `start` to `last`.
/// `start` itself is not repeated.
pub fn straight_tail(start: InkPoint, last: InkPoint, step_pt: f64) -> Vec<InkPoint> {
    let (x0, y0) = (start.x_pt(), start.y_pt());
    let (ex, ey) = snap_straight((x0, y0), (last.x_pt(), last.y_pt()));
    let len = (ex - x0).hypot(ey - y0);
    let n = if step_pt > 0.0 && len.is_finite() {
        ((len / step_pt).floor() as u32).max(2)
    } else {
        1
    };
    let known = |v: i32, fallback: i32| if v == super::UNKNOWN { fallback } else { v };
    (1..=n)
        .map(|k| {
            let t = f64::from(k) / f64::from(n);
            let at = InkPoint::new(x0 + (ex - x0) * t, y0 + (ey - y0) * t, 0);
            InkPoint {
                x: at.x,
                y: at.y,
                pressure: known(last.pressure, start.pressure),
                altitude: known(last.altitude, start.altitude),
                azimuth: known(last.azimuth, start.azimuth),
                roll: known(last.roll, start.roll),
                t: start.t + ((f64::from(last.t - start.t)) * t).round() as i32,
            }
        })
        .collect()
}

/// A whole stroke once the straight-line behavior started at sample
/// `from` (the held finger landed mid-stroke): the samples up to `from` as
/// drawn, then [`straight_tail`] to the last sample. With `from` at or
/// past the last sample nothing changes.
pub fn straighten_from(points: &[InkPoint], from: usize, step_pt: f64) -> Vec<InkPoint> {
    match (points.get(from), points.last()) {
        (Some(&start), Some(&last)) if from + 1 < points.len() => {
            let mut out = points[..=from].to_vec();
            out.extend(straight_tail(start, last, step_pt));
            out
        }
        _ => points.to_vec(),
    }
}

/// What the app does with a finger touch.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FingerVerdict {
    /// The finger is the modifier: keep it out of scroll and zoom, show
    /// the chip.
    Modifier,
    /// A normal gesture (scroll, zoom, or a touch on a toolbar).
    Gesture,
    /// Ignore the touch (a palm).
    Ignore,
    /// The modifier finger lifted: the pen goes back, the chip fades.
    Released,
}

#[derive(Clone, Copy, Debug, PartialEq)]
struct Held {
    id: u64,
    start: P,
}

/// Follows the finger touches of one canvas and decides which one is the
/// modifier. One finger at a time counts (PEN-31: two fingers are
/// reserved).
#[derive(Clone, Debug, Default, PartialEq)]
pub struct ModifierTracker {
    held: Option<Held>,
    /// Fingers that turned into gestures, until they lift.
    gestures: Vec<u64>,
}

impl ModifierTracker {
    pub fn new() -> Self {
        Self::default()
    }

    /// A finger touched down at `p` (pt). `radius` is the contact radius in
    /// pt when the platform reports one; `on_page` is false on a toolbar
    /// or panel.
    pub fn finger_down(
        &mut self,
        id: u64,
        p: P,
        radius: Option<f64>,
        on_page: bool,
    ) -> FingerVerdict {
        if radius.is_some_and(|r| r >= PALM_RADIUS_PT) {
            return FingerVerdict::Ignore;
        }
        if !on_page || self.held.is_some() {
            self.gestures.push(id);
            return FingerVerdict::Gesture;
        }
        self.held = Some(Held { id, start: p });
        FingerVerdict::Modifier
    }

    /// The finger moved to `p`. Past 10 pt the modifier ends and the
    /// finger becomes a normal gesture.
    pub fn finger_move(&mut self, id: u64, p: P) -> FingerVerdict {
        match self.held {
            Some(h) if h.id == id => {
                if (p.0 - h.start.0).hypot(p.1 - h.start.1) > MOVE_LIMIT_PT {
                    self.held = None;
                    self.gestures.push(id);
                    FingerVerdict::Gesture
                } else {
                    FingerVerdict::Modifier
                }
            }
            _ if self.gestures.contains(&id) => FingerVerdict::Gesture,
            _ => FingerVerdict::Ignore,
        }
    }

    /// The finger lifted (or the system cancelled it).
    pub fn finger_up(&mut self, id: u64) -> FingerVerdict {
        if self.held.is_some_and(|h| h.id == id) {
            self.held = None;
            return FingerVerdict::Released;
        }
        if let Some(k) = self.gestures.iter().position(|g| *g == id) {
            self.gestures.remove(k);
            return FingerVerdict::Gesture;
        }
        FingerVerdict::Ignore
    }

    /// Whether a modifier finger is held now.
    pub fn is_held(&self) -> bool {
        self.held.is_some()
    }

    /// Where the modifier finger touched down, for the chip.
    pub fn held_at(&self) -> Option<P> {
        self.held.map(|h| h.start)
    }

    /// Forgets every touch (the canvas lost its touches).
    pub fn reset(&mut self) {
        self.held = None;
        self.gestures.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_table_matches_the_spec() {
        let s = FingerModifierSettings::default();
        let ctx = ModifierContext::default();
        assert_eq!(behavior_for(&s, "highlighter", ctx), Behavior::Fill);
        for pen in ["ballpoint", "fountain", "pencil", "calligraphy"] {
            assert_eq!(behavior_for(&s, pen, ctx), Behavior::StraightLine);
        }
        assert_eq!(behavior_for(&s, "eraser", ctx), Behavior::OtherEraser);
        assert_eq!(behavior_for(&s, "lasso", ctx), Behavior::AddToSelection);
        assert_eq!(behavior_for(&s, "shapes", ctx), Behavior::KeepProportions);
        assert_eq!(behavior_for(&s, "tape", ctx), Behavior::Nothing);
        assert_eq!(behavior_for(&s, "text", ctx), Behavior::Nothing);
    }

    #[test]
    fn nothing_is_always_last() {
        for g in ToolGroup::ALL {
            assert_eq!(g.choices().last(), Some(&Behavior::Nothing));
            assert_eq!(g.choices()[0], g.default_behavior());
        }
    }

    #[test]
    fn finger_drawing_read_mode_and_the_switch_turn_it_off() {
        let mut s = FingerModifierSettings::default();
        let draw = ModifierContext {
            finger_drawing: true,
            read_mode: false,
        };
        let read = ModifierContext {
            finger_drawing: false,
            read_mode: true,
        };
        assert_eq!(behavior_for(&s, "highlighter", draw), Behavior::Nothing);
        assert_eq!(behavior_for(&s, "highlighter", read), Behavior::Nothing);
        s.enabled = false;
        assert_eq!(
            behavior_for(&s, "highlighter", ModifierContext::default()),
            Behavior::Nothing
        );
    }

    #[test]
    fn settings_round_trip_through_synced_values() {
        let mut s = FingerModifierSettings::default();
        s.set(ToolGroup::Highlighter, Behavior::StraightLine);
        s.set(ToolGroup::Lasso, Behavior::Nothing);
        // A choice the pen can't make is ignored.
        s.set(ToolGroup::Pen, Behavior::Fill);
        s.enabled = false;
        let values = s.to_values();
        assert!(values.contains(&("gestures.fingerModifier".into(), "false".into())));
        assert!(values.contains(&(
            "gestures.fingerModifier.highlighter".into(),
            "\"straightLine\"".into()
        )));
        let back = FingerModifierSettings::from_values(|k| {
            values
                .iter()
                .find(|(key, _)| key == k)
                .map(|(_, v)| v.clone())
        });
        assert_eq!(back, s);
        assert_eq!(back.get(ToolGroup::Pen), Behavior::StraightLine);
    }

    #[test]
    fn unusable_values_keep_the_default() {
        let s = FingerModifierSettings::from_values(|k| match k {
            "gestures.fingerModifier" => Some("\"yes\"".into()),
            "gestures.fingerModifier.eraser" => Some("\"fill\"".into()),
            "gestures.fingerModifier.shapes" => Some("not json".into()),
            _ => None,
        });
        assert_eq!(s, FingerModifierSettings::default());
    }

    #[test]
    fn straight_lines_snap_to_fifteen_degrees() {
        let e = snap_straight((0.0, 0.0), (100.0, 3.0));
        assert_eq!(e.1, 0.0);
        assert!((e.0 - 100.045).abs() < 0.01);
        let e = snap_straight((0.0, 0.0), (100.0, 95.0));
        assert!((e.0 - e.1).abs() < 1e-9, "45°: {e:?}");
        let e = snap_straight((10.0, 10.0), (10.0, -50.0));
        assert_eq!(e.0, 10.0);
        let e = snap_straight((0.0, 0.0), (100.0, 27.0));
        let a = e.1.atan2(e.0).to_degrees();
        assert!((a - 15.0).abs() < 1e-9);
    }

    #[test]
    fn a_still_finger_is_the_modifier_until_it_lifts() {
        let mut t = ModifierTracker::new();
        assert_eq!(
            t.finger_down(1, (100.0, 100.0), Some(8.0), true),
            FingerVerdict::Modifier
        );
        assert!(t.is_held());
        assert_eq!(t.finger_move(1, (104.0, 103.0)), FingerVerdict::Modifier);
        assert_eq!(t.finger_up(1), FingerVerdict::Released);
        assert!(!t.is_held());
    }

    #[test]
    fn a_moving_finger_becomes_a_gesture() {
        let mut t = ModifierTracker::new();
        t.finger_down(1, (100.0, 100.0), None, true);
        assert_eq!(t.finger_move(1, (108.0, 107.0)), FingerVerdict::Gesture);
        assert!(!t.is_held());
        assert_eq!(t.finger_move(1, (150.0, 150.0)), FingerVerdict::Gesture);
        assert_eq!(t.finger_up(1), FingerVerdict::Gesture);
    }

    #[test]
    fn palms_toolbars_and_second_fingers() {
        let mut t = ModifierTracker::new();
        assert_eq!(
            t.finger_down(1, (0.0, 0.0), Some(40.0), true),
            FingerVerdict::Ignore
        );
        assert!(!t.is_held());
        assert_eq!(
            t.finger_down(2, (0.0, 0.0), Some(5.0), false),
            FingerVerdict::Gesture
        );
        assert!(!t.is_held());
        assert_eq!(
            t.finger_down(3, (50.0, 50.0), Some(5.0), true),
            FingerVerdict::Modifier
        );
        // Only one finger counts.
        assert_eq!(
            t.finger_down(4, (60.0, 60.0), Some(5.0), true),
            FingerVerdict::Gesture
        );
        assert_eq!(t.held_at(), Some((50.0, 50.0)));
        t.reset();
        assert!(!t.is_held());
    }

    #[test]
    fn a_hundred_still_fingers_all_become_modifiers() {
        // "With a pen and one held finger, the second behavior starts in 98
        // of 100 attempts and never causes a scroll or zoom": a finger
        // that trembles up to a few points stays the modifier.
        let mut t = ModifierTracker::new();
        let mut started = 0;
        for k in 0..100u64 {
            let p = (200.0 + k as f64, 300.0);
            if t.finger_down(k, p, Some(6.0 + (k % 7) as f64), true) == FingerVerdict::Modifier {
                let mut ok = true;
                for step in 0..30 {
                    let wobble = ((step * 7 + k as usize) % 9) as f64 - 4.0;
                    if t.finger_move(k, (p.0 + wobble, p.1 - wobble / 2.0))
                        != FingerVerdict::Modifier
                    {
                        ok = false;
                    }
                }
                if ok {
                    started += 1;
                }
            }
            assert_ne!(t.finger_up(k), FingerVerdict::Gesture);
        }
        assert!(started >= 98);
    }

    #[test]
    fn a_finger_landing_mid_stroke_switches_from_that_sample() {
        // T4: the held finger may land while the pen draws. The touch model
        // makes it the held finger at once, and the stroke turns straight
        // from the sample where it landed; what was drawn before stays.
        use crate::touch::{Meaning, Phase, Pointer, Touch, TouchModel};
        let mut model = TouchModel::new();
        let mut samples: Vec<InkPoint> = Vec::new();
        let mut from = None;
        for i in 0..40u32 {
            let t = f64::from(i) * 8.0;
            // A wavy line; the finger lands after 20 samples.
            let (x, y) = (
                100.0 + f64::from(i) * 3.0,
                100.0 + (f64::from(i) * 0.4).sin() * 4.0,
            );
            let phase = if i == 0 { Phase::Down } else { Phase::Move };
            let pen = Touch {
                id: 1,
                pointer: Pointer::Pen,
                phase,
                at: (x, y),
                radius: None,
                t_ms: t,
                on_object: false,
            };
            assert_eq!(model.touch(pen), Meaning::DrawingStroke);
            samples.push(InkPoint::new(x, y, i * 8).with_pressure(0.4));
            if i == 20 {
                let finger = Touch {
                    id: 2,
                    pointer: Pointer::Finger,
                    phase: Phase::Down,
                    at: (500.0, 700.0),
                    radius: Some(12.0),
                    t_ms: t + 1.0,
                    on_object: false,
                };
                assert_eq!(model.touch(finger), Meaning::HeldFinger);
                from = Some(samples.len() - 1);
            }
        }
        let from = from.unwrap();
        let line = straighten_from(&samples, from, 0.0);
        assert_eq!(line[..=from], samples[..=from]);
        assert_eq!(line.len(), from + 2);
        let (a, b) = (line[from], line[from + 1]);
        // Straight from that sample, snapped to a 15° step (here level),
        // ending with the pen's last pressure and time.
        assert_eq!(a.y, b.y);
        assert_eq!((b.t, b.pressure), (samples[39].t, samples[39].pressure));
        let length = (b.x_pt() - a.x_pt()).hypot(b.y_pt() - a.y_pt());
        let wanted = (samples[39].x_pt() - a.x_pt()).hypot(samples[39].y_pt() - a.y_pt());
        assert!((length - wanted).abs() < 0.02);
        // The last sample, or past it: nothing to straighten.
        assert_eq!(straighten_from(&samples, 39, 0.0), samples);
        assert_eq!(straighten_from(&samples, 99, 2.0), samples);
        // With a step (Android, HarmonyOS) a sample every 2 pt, the last
        // one at the snapped end, times rising to the pen's.
        let stepped = straighten_from(&samples, from, 2.0);
        let tail = &stepped[from + 1..];
        assert_eq!(tail.len(), (length / 2.0).floor() as usize);
        assert_eq!(tail.last().map(|p| (p.x, p.y, p.t)), Some((b.x, b.y, b.t)));
        assert!(
            tail.windows(2)
                .all(|w| w[0].t <= w[1].t && w[0].y == w[1].y)
        );
        // A pen without pressure keeps the pressure it had.
        let mut flat = samples.clone();
        flat[39].pressure = crate::ink::UNKNOWN;
        assert_eq!(
            straight_tail(flat[from], flat[39], 0.0)[0].pressure,
            flat[from].pressure
        );
        // A fill takes the whole stroke instead.
        assert!(Behavior::Fill.applies_to_whole_stroke());
        assert!(!Behavior::StraightLine.applies_to_whole_stroke());
    }
}
