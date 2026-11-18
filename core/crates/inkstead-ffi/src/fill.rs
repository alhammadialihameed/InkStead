// SPDX-License-Identifier: GPL-3.0-or-later

//! Finger modifiers (PEN-31) and fill within lines (PEN-32).

use std::sync::{Arc, Mutex};

use inkstead_core::ink::fill as cfill;
use inkstead_core::ink::modifier as cmod;

use crate::canvas::{CanvasObject, EraseFilter};
use crate::ink::{InkPage, InkPoint, PageChange, Rect, lock, path_points};
use crate::{InkLibrary, InksteadError};

/// The finger modifier settings: the main switch and the second behavior
/// per tool group (`fill`, `straightLine`, `otherEraser`,
/// `addToSelection`, `removeFromSelection`, `keepProportions`,
/// `fromCenter`, `nothing`).
#[derive(Clone, Debug, PartialEq, Eq, uniffi::Record)]
pub struct FingerModifiers {
    pub enabled: bool,
    pub highlighter: String,
    pub pen: String,
    pub eraser: String,
    pub lasso: String,
    pub shapes: String,
}

impl From<cmod::FingerModifierSettings> for FingerModifiers {
    fn from(s: cmod::FingerModifierSettings) -> Self {
        use cmod::ToolGroup as G;
        FingerModifiers {
            enabled: s.enabled,
            highlighter: s.get(G::Highlighter).as_str().into(),
            pen: s.get(G::Pen).as_str().into(),
            eraser: s.get(G::Eraser).as_str().into(),
            lasso: s.get(G::Lasso).as_str().into(),
            shapes: s.get(G::Shapes).as_str().into(),
        }
    }
}

impl FingerModifiers {
    pub(crate) fn core(&self) -> cmod::FingerModifierSettings {
        use cmod::ToolGroup as G;
        let mut s = cmod::FingerModifierSettings {
            enabled: self.enabled,
            ..Default::default()
        };
        for (g, name) in [
            (G::Highlighter, &self.highlighter),
            (G::Pen, &self.pen),
            (G::Eraser, &self.eraser),
            (G::Lasso, &self.lasso),
            (G::Shapes, &self.shapes),
        ] {
            if let Some(b) = cmod::Behavior::parse(name) {
                s.set(g, b);
            }
        }
        s
    }
}

/// The defaults of PEN-31 (all on).
#[uniffi::export]
pub fn finger_modifier_defaults() -> FingerModifiers {
    cmod::FingerModifierSettings::default().into()
}

/// The settings rows, in order: `highlighter`, `pen`, `eraser`, `lasso`,
/// `shapes`.
#[uniffi::export]
pub fn finger_modifier_groups() -> Vec<String> {
    cmod::ToolGroup::ALL
        .iter()
        .map(|g| g.as_str().to_owned())
        .collect()
}

/// What a tool group can do with a held finger, the default first and
/// `nothing` last. Empty for an unknown group.
#[uniffi::export]
pub fn finger_modifier_choices(group: String) -> Vec<String> {
    cmod::ToolGroup::parse(&group)
        .map(|g| g.choices().iter().map(|b| b.as_str().to_owned()).collect())
        .unwrap_or_default()
}

/// The group of a toolbar tool id, or `None` for tools without a second
/// behavior.
#[uniffi::export]
pub fn finger_modifier_group(tool: String) -> Option<String> {
    cmod::ToolGroup::for_tool(&tool).map(|g| g.as_str().to_owned())
}

/// The second behavior a held finger gives `tool` now (`nothing` when
/// modifiers are off, fingers draw or the page is in read mode).
#[uniffi::export]
pub fn finger_modifier_for(
    settings: FingerModifiers,
    tool: String,
    finger_drawing: bool,
    read_mode: bool,
) -> String {
    cmod::behavior_for(
        &settings.core(),
        &tool,
        cmod::ModifierContext {
            finger_drawing,
            read_mode,
        },
    )
    .as_str()
    .to_owned()
}

/// Whether a finger landing mid-stroke changes the whole stroke (`fill`)
/// rather than only the part from that point.
#[uniffi::export]
pub fn finger_modifier_whole_stroke(behavior: String) -> bool {
    cmod::Behavior::parse(&behavior).is_some_and(cmod::Behavior::applies_to_whole_stroke)
}

/// The end point `[x, y]` of a straight line from `(x0, y0)` toward
/// `(x1, y1)`, snapped to 15° steps, length kept.
#[uniffi::export]
pub fn snap_straight_line(x0: f32, y0: f32, x1: f32, y1: f32) -> Vec<f32> {
    let e = cmod::snap_straight(
        (f64::from(x0), f64::from(y0)),
        (f64::from(x1), f64::from(y1)),
    );
    vec![e.0 as f32, e.1 as f32]
}

/// The straight part of a stroke once a held finger turned on the straight
/// line at sample `start`, with the pen now at `last`: snapped to 15°
/// steps, a sample every `step_pt` (0: only the end), pressure and tilt
/// from `last`, times from `start` to `last`. The app keeps its samples up
/// to `start` and adds these.
#[uniffi::export]
pub fn straight_line_tail(start: InkPoint, last: InkPoint, step_pt: f32) -> Vec<InkPoint> {
    match (start.to_core(), last.to_core()) {
        (Some(a), Some(b)) => cmod::straight_tail(a, b, f64::from(step_pt))
            .iter()
            .map(InkPoint::from_core)
            .collect(),
        _ => Vec::new(),
    }
}

/// The pencil's grain seed for a stroke id (the same on every device).
#[uniffi::export]
pub fn pencil_grain_seed(stroke_id: String) -> u32 {
    inkstead_core::ink::grain::seed_of(&stroke_id)
}

/// How much graphite the paper takes at `(x, y)` pt for a stroke seeded
/// with `seed`: 0 to 1. The renderers' shaders give the same values.
#[uniffi::export]
pub fn pencil_grain_at(seed: u32, x: f32, y: f32) -> f32 {
    inkstead_core::ink::grain::grain_at(seed, f64::from(x), f64::from(y))
}

/// What the app does with a finger touch.
#[derive(Clone, Copy, Debug, PartialEq, Eq, uniffi::Enum)]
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

impl From<cmod::FingerVerdict> for FingerVerdict {
    fn from(v: cmod::FingerVerdict) -> Self {
        match v {
            cmod::FingerVerdict::Modifier => FingerVerdict::Modifier,
            cmod::FingerVerdict::Gesture => FingerVerdict::Gesture,
            cmod::FingerVerdict::Ignore => FingerVerdict::Ignore,
            cmod::FingerVerdict::Released => FingerVerdict::Released,
        }
    }
}

/// Follows the finger touches of one canvas and says which one is the
/// modifier (one finger at a time). Positions and radius in pt.
#[derive(uniffi::Object)]
pub struct FingerModifierTracker {
    inner: Mutex<cmod::ModifierTracker>,
}

#[uniffi::export]
impl FingerModifierTracker {
    #[uniffi::constructor]
    pub fn new() -> Arc<Self> {
        Arc::new(FingerModifierTracker {
            inner: Mutex::new(cmod::ModifierTracker::new()),
        })
    }

    /// A finger touched down. `radius` is the contact radius when the
    /// platform reports one; `on_page` is false on toolbars and panels.
    pub fn finger_down(
        &self,
        id: u64,
        x: f32,
        y: f32,
        radius: Option<f32>,
        on_page: bool,
    ) -> FingerVerdict {
        lock(&self.inner)
            .finger_down(
                id,
                (f64::from(x), f64::from(y)),
                radius.map(f64::from),
                on_page,
            )
            .into()
    }

    pub fn finger_move(&self, id: u64, x: f32, y: f32) -> FingerVerdict {
        lock(&self.inner)
            .finger_move(id, (f64::from(x), f64::from(y)))
            .into()
    }

    /// The finger lifted or was cancelled.
    pub fn finger_up(&self, id: u64) -> FingerVerdict {
        lock(&self.inner).finger_up(id).into()
    }

    pub fn is_held(&self) -> bool {
        lock(&self.inner).is_held()
    }

    /// Where the modifier finger touched down (`[x, y]`), for the chip;
    /// empty when none is held.
    pub fn held_at(&self) -> Vec<f32> {
        lock(&self.inner)
            .held_at()
            .map(|p| vec![p.0 as f32, p.1 as f32])
            .unwrap_or_default()
    }

    pub fn reset(&self) {
        lock(&self.inner).reset();
    }
}

#[uniffi::export]
impl InkLibrary {
    /// The synced finger modifier settings (defaults until set).
    pub fn finger_modifiers(&self) -> Result<FingerModifiers, InksteadError> {
        Ok(self.inner.finger_modifiers()?.into())
    }

    pub fn set_finger_modifiers(&self, modifiers: FingerModifiers) -> Result<(), InksteadError> {
        Ok(self.inner.set_finger_modifiers(&modifiers.core())?)
    }

    /// Gap closing for fill within lines, mm (2 until set, 0 to 5).
    pub fn fill_gap_mm(&self) -> Result<f32, InksteadError> {
        Ok(self.inner.fill_gap_mm()? as f32)
    }

    pub fn set_fill_gap_mm(&self, mm: f32) -> Result<(), InksteadError> {
        Ok(self.inner.set_fill_gap_mm(f64::from(mm))?)
    }
}

/// A rendered page under the ink (a PDF page) whose dark pixels hold
/// paint: pixel `(i, j)` covers `x + i * scale` .. `x + (i + 1) * scale`
/// (pt), `coverage` one byte per pixel, 128 and above is a line.
#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct FillBorderImage {
    pub x: f32,
    pub y: f32,
    pub scale: f32,
    pub width: u32,
    pub height: u32,
    pub coverage: Vec<u8>,
}

/// A fill being drawn (the wet fill). Feed it pen samples and draw the
/// outline it returns: rings of `[x0, y0, x1, y1, ...]` separated by one
/// `NaN, NaN` pair, filled with the nonzero rule.
#[derive(uniffi::Object)]
pub struct FillStroke {
    inner: Mutex<cfill::FillSession>,
}

#[uniffi::export]
impl FillStroke {
    /// Adds pen samples and returns the outline so far.
    pub fn add_points(&self, points: Vec<InkPoint>) -> Vec<f32> {
        let mut s = lock(&self.inner);
        s.add_points(&path_points(points));
        cfill::flat_rings(&s.outline())
    }

    pub fn outline(&self) -> Vec<f32> {
        cfill::flat_rings(&lock(&self.inner).outline())
    }

    /// False when the pen started where it can't paint (deep in a line).
    pub fn can_paint(&self) -> bool {
        lock(&self.inner).can_paint()
    }
}

#[uniffi::export]
impl InkPage {
    /// Starts a fill at the pen's first point. `view` is the visible part
    /// of the page (pt); `width_mm` the brush (the highlighter width) and
    /// `gap_mm` the gap closing; `pdf` the rendered PDF page under the
    /// ink, if any.
    pub fn begin_fill(
        &self,
        x: f32,
        y: f32,
        view: Rect,
        width_mm: f32,
        gap_mm: f32,
        pdf: Option<FillBorderImage>,
    ) -> Arc<FillStroke> {
        let settings = cfill::FillSettings::from_mm(f64::from(width_mm), f64::from(gap_mm));
        let view = [
            f64::from(view.x),
            f64::from(view.y),
            f64::from(view.x + view.width),
            f64::from(view.y + view.height),
        ];
        let pdf = pdf.map(|i| cfill::BorderImage {
            x: f64::from(i.x),
            y: f64::from(i.y),
            scale: f64::from(i.scale),
            width: i.width,
            height: i.height,
            coverage: i.coverage,
        });
        let session = self
            .editor()
            .begin_fill((f64::from(x), f64::from(y)), view, &settings, pdf);
        Arc::new(FillStroke {
            inner: Mutex::new(session),
        })
    }

    /// Keeps the fill as one object under the ink of the active layer.
    /// `None` when nothing was painted. One undo step.
    pub fn commit_fill(
        &self,
        fill: Arc<FillStroke>,
        color: String,
        opacity: f32,
    ) -> Result<Option<CanvasObject>, InksteadError> {
        let rings = lock(&fill.inner).outline();
        Ok(self
            .editor()
            .add_fill(&rings, &color, f64::from(opacity))?
            .map(Into::into))
    }

    /// Erases fills only, with the whole (`precise` false) or precise
    /// eraser. The normal eraser calls already include fills. One undo
    /// step.
    pub fn erase_fills(
        &self,
        path: Vec<InkPoint>,
        radius: f32,
        precise: bool,
        filter: EraseFilter,
    ) -> PageChange {
        self.editor()
            .erase_fills(
                &path_points(path),
                f64::from(radius),
                precise,
                &filter.to_core(),
            )
            .into()
    }
}

/// The outline of a fill object where it is now (for an object read from
/// JSON outside a page): rings separated by `NaN, NaN`.
#[uniffi::export]
pub fn fill_outline(json: String) -> Vec<f32> {
    cfill::view_path_json(&json)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn settings_map_both_ways() {
        let mut s = finger_modifier_defaults();
        assert_eq!(s.highlighter, "fill");
        s.lasso = "removeFromSelection".into();
        s.pen = "fill".into(); // not a pen choice: ignored
        let back: FingerModifiers = s.core().into();
        assert_eq!(back.lasso, "removeFromSelection");
        assert_eq!(back.pen, "straightLine");
        assert_eq!(
            finger_modifier_choices("eraser".into()),
            vec!["otherEraser", "nothing"]
        );
        assert_eq!(
            finger_modifier_group("fountain".into()).as_deref(),
            Some("pen")
        );
        assert_eq!(
            finger_modifier_for(back, "highlighter".into(), false, false),
            "fill"
        );
        assert!(finger_modifier_whole_stroke("fill".into()));
    }

    #[test]
    fn tracker_through_the_binding() {
        let t = FingerModifierTracker::new();
        assert_eq!(
            t.finger_down(7, 10.0, 10.0, Some(5.0), true),
            FingerVerdict::Modifier
        );
        assert_eq!(t.held_at(), vec![10.0, 10.0]);
        assert_eq!(t.finger_up(7), FingerVerdict::Released);
        assert!(t.held_at().is_empty());
    }

    #[test]
    fn snap() {
        assert_eq!(snap_straight_line(0.0, 0.0, 10.0, 0.2)[1], 0.0);
        let p = |x: f32, y: f32, t: u32| InkPoint {
            x,
            y,
            pressure: 0.5,
            altitude: f32::NAN,
            azimuth: f32::NAN,
            t_ms: t,
        };
        let tail = straight_line_tail(p(0.0, 0.0, 0), p(10.0, 0.4, 100), 2.0);
        assert_eq!(tail.len(), 5);
        assert!(
            tail.iter()
                .all(|q| q.y == 0.0 && (q.pressure - 0.5).abs() < 1e-3)
        );
        assert_eq!((tail[4].x, tail[4].t_ms), (10.01, 100));
        assert_eq!(
            straight_line_tail(p(0.0, 0.0, 0), p(10.0, 0.4, 100), 0.0).len(),
            1
        );
        assert_eq!(pencil_grain_seed("s-test".into()), 0xf529_8b5d);
        // #336: a line at 20° (as StraightLineFingerTest writes it) snaps to 15°.
        let slope = 20f32.to_radians().tan();
        let last = p(500.0, 500.0 * slope + 6.0 * (39f32).sin(), 248);
        let line = straight_line_tail(p(0.0, 0.0, 0), last, 2.0);
        let end = line.last().unwrap();
        let deg = f64::from(end.y).atan2(f64::from(end.x)).to_degrees();
        assert!((deg - 15.0).abs() < 0.05, "{deg}°");
        assert!(line.len() > 200);
    }

    #[test]
    fn fill_outline_of_json() {
        let json = r#"{"type":"fill","paths":[[0,0,10,0,10,10,0,10]],"bbox":[0,0,10,10],"x":5,"y":5,"w":10,"h":10}"#;
        let flat = fill_outline(json.into());
        assert_eq!(flat[..2], [5.0, 5.0]);
        assert_eq!(cfill::rings_from_flat(&flat).len(), 1);
    }
}
