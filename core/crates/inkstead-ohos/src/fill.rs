// SPDX-License-Identifier: GPL-3.0-or-later

//! Finger modifiers (PEN-31) and fill within lines (PEN-32), the same
//! calls as the UniFFI bindings.

// The free functions are called only from ArkTS.
#![cfg_attr(test, allow(dead_code))]

use std::sync::{Arc, Mutex};

use inkstead_core::ink::fill as cfill;
use inkstead_core::ink::modifier as cmod;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::canvas::{CanvasObject, EraseFilter};
use crate::ink::{InkPage, InkPoint, PageChange, Rect, lock, path_points};
use crate::{InkLibrary, to_js_error};

/// The finger modifier settings: the main switch and the second behavior
/// per tool group (`fill`, `straightLine`, `otherEraser`,
/// `addToSelection`, `removeFromSelection`, `keepProportions`,
/// `fromCenter`, `nothing`).
#[napi(object)]
pub struct FingerModifiers {
    pub enabled: bool,
    pub highlighter: String,
    pub pen: String,
    pub eraser: String,
    pub lasso: String,
    pub shapes: String,
}

fn to_js(s: cmod::FingerModifierSettings) -> FingerModifiers {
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

fn to_core(m: &FingerModifiers) -> cmod::FingerModifierSettings {
    use cmod::ToolGroup as G;
    let mut s = cmod::FingerModifierSettings {
        enabled: m.enabled,
        ..Default::default()
    };
    for (g, name) in [
        (G::Highlighter, &m.highlighter),
        (G::Pen, &m.pen),
        (G::Eraser, &m.eraser),
        (G::Lasso, &m.lasso),
        (G::Shapes, &m.shapes),
    ] {
        if let Some(b) = cmod::Behavior::parse(name) {
            s.set(g, b);
        }
    }
    s
}

#[napi]
pub fn finger_modifier_defaults() -> FingerModifiers {
    to_js(cmod::FingerModifierSettings::default())
}

#[napi]
pub fn finger_modifier_groups() -> Vec<String> {
    cmod::ToolGroup::ALL
        .iter()
        .map(|g| g.as_str().to_owned())
        .collect()
}

#[napi]
pub fn finger_modifier_choices(group: String) -> Vec<String> {
    cmod::ToolGroup::parse(&group)
        .map(|g| g.choices().iter().map(|b| b.as_str().to_owned()).collect())
        .unwrap_or_default()
}

#[napi]
pub fn finger_modifier_group(tool: String) -> Option<String> {
    cmod::ToolGroup::for_tool(&tool).map(|g| g.as_str().to_owned())
}

#[napi]
pub fn finger_modifier_for(
    settings: FingerModifiers,
    tool: String,
    finger_drawing: bool,
    read_mode: bool,
) -> String {
    cmod::behavior_for(
        &to_core(&settings),
        &tool,
        cmod::ModifierContext {
            finger_drawing,
            read_mode,
        },
    )
    .as_str()
    .to_owned()
}

#[napi]
pub fn finger_modifier_whole_stroke(behavior: String) -> bool {
    cmod::Behavior::parse(&behavior).is_some_and(cmod::Behavior::applies_to_whole_stroke)
}

/// The straight part of a stroke once a held finger turned on the straight
/// line at sample `start`, with the pen now at `last`: snapped to 15°
/// steps, a sample every `stepPt` (0: only the end), pressure and tilt
/// from `last`, times from `start` to `last`. The app keeps its samples up
/// to `start` and adds these.
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn straight_line_tail(start: InkPoint, last: InkPoint, step_pt: f64) -> Vec<InkPoint> {
    match (start.to_core(), last.to_core()) {
        (Some(a), Some(b)) => cmod::straight_tail(a, b, step_pt)
            .iter()
            .map(InkPoint::from_core)
            .collect(),
        _ => Vec::new(),
    }
}

/// The pencil's grain seed for a stroke id (the same on every device).
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn pencil_grain_seed(stroke_id: String) -> u32 {
    inkstead_core::ink::grain::seed_of(&stroke_id)
}

/// How much graphite the paper takes at `(x, y)` pt for a stroke seeded
/// with `seed`: 0 to 1.
#[napi]
#[cfg_attr(test, allow(dead_code))] // N-API registers it; test builds leave that out.
pub fn pencil_grain_at(seed: u32, x: f64, y: f64) -> f64 {
    f64::from(inkstead_core::ink::grain::grain_at(seed, x, y))
}

/// `[x, y]`: the end of a straight line snapped to 15° steps.
#[napi]
pub fn snap_straight_line(x0: f64, y0: f64, x1: f64, y1: f64) -> Vec<f64> {
    let e = cmod::snap_straight((x0, y0), (x1, y1));
    vec![e.0, e.1]
}

fn verdict(v: cmod::FingerVerdict) -> String {
    match v {
        cmod::FingerVerdict::Modifier => "modifier",
        cmod::FingerVerdict::Gesture => "gesture",
        cmod::FingerVerdict::Ignore => "ignore",
        cmod::FingerVerdict::Released => "released",
    }
    .to_owned()
}

/// Follows the finger touches of one canvas. Every call answers
/// `modifier`, `gesture`, `ignore` or `released`.
#[napi]
pub struct FingerModifierTracker {
    inner: Arc<Mutex<cmod::ModifierTracker>>,
}

#[napi]
pub fn new_finger_modifier_tracker() -> FingerModifierTracker {
    FingerModifierTracker {
        inner: Arc::new(Mutex::new(cmod::ModifierTracker::new())),
    }
}

#[napi]
impl FingerModifierTracker {
    /// `radius` is the contact radius in pt when the system reports it.
    #[napi]
    pub fn finger_down(
        &self,
        id: i64,
        x: f64,
        y: f64,
        radius: Option<f64>,
        on_page: bool,
    ) -> String {
        verdict(lock(&self.inner).finger_down(id as u64, (x, y), radius, on_page))
    }

    #[napi]
    pub fn finger_move(&self, id: i64, x: f64, y: f64) -> String {
        verdict(lock(&self.inner).finger_move(id as u64, (x, y)))
    }

    #[napi]
    pub fn finger_up(&self, id: i64) -> String {
        verdict(lock(&self.inner).finger_up(id as u64))
    }

    #[napi]
    pub fn is_held(&self) -> bool {
        lock(&self.inner).is_held()
    }

    /// `[x, y]` of the held finger, empty when none.
    #[napi]
    pub fn held_at(&self) -> Vec<f64> {
        lock(&self.inner)
            .held_at()
            .map(|p| vec![p.0, p.1])
            .unwrap_or_default()
    }

    #[napi]
    pub fn reset(&self) {
        lock(&self.inner).reset();
    }
}

#[napi]
impl InkLibrary {
    #[napi]
    pub fn finger_modifiers(&self) -> Result<FingerModifiers> {
        Ok(to_js(self.inner.finger_modifiers().map_err(to_js_error)?))
    }

    #[napi]
    pub fn set_finger_modifiers(&self, m: FingerModifiers) -> Result<()> {
        self.inner
            .set_finger_modifiers(&to_core(&m))
            .map_err(to_js_error)
    }

    #[napi]
    pub fn fill_gap_mm(&self) -> Result<f64> {
        self.inner.fill_gap_mm().map_err(to_js_error)
    }

    #[napi]
    pub fn set_fill_gap_mm(&self, mm: f64) -> Result<()> {
        self.inner.set_fill_gap_mm(mm).map_err(to_js_error)
    }
}

/// A rendered PDF page under the ink: pixel `(i, j)` covers
/// `x + i * scale` (pt); `coverage` one byte per pixel, 128 and above is a
/// line.
#[napi(object)]
pub struct FillBorderImage {
    pub x: f64,
    pub y: f64,
    pub scale: f64,
    pub width: u32,
    pub height: u32,
    pub coverage: Vec<u8>,
}

/// A fill being drawn. Outlines are rings of `[x0, y0, ...]` separated by
/// one `NaN, NaN` pair, filled with the nonzero rule.
#[napi]
pub struct FillStroke {
    inner: Arc<Mutex<cfill::FillSession>>,
}

fn flat(rings: &[Vec<(f64, f64)>]) -> Vec<f64> {
    cfill::flat_rings(rings)
        .into_iter()
        .map(f64::from)
        .collect()
}

#[napi]
impl FillStroke {
    #[napi]
    pub fn add_points(&self, points: Vec<InkPoint>) -> Vec<f64> {
        let mut s = lock(&self.inner);
        s.add_points(&path_points(&points));
        flat(&s.outline())
    }

    #[napi]
    pub fn outline(&self) -> Vec<f64> {
        flat(&lock(&self.inner).outline())
    }

    #[napi]
    pub fn can_paint(&self) -> bool {
        lock(&self.inner).can_paint()
    }
}

#[napi]
impl InkPage {
    /// Starts a fill at the pen's first point (see the UniFFI docs).
    #[napi]
    pub fn begin_fill(
        &self,
        x: f64,
        y: f64,
        view: Rect,
        width_mm: f64,
        gap_mm: f64,
        pdf: Option<FillBorderImage>,
    ) -> FillStroke {
        let settings = cfill::FillSettings::from_mm(width_mm, gap_mm);
        let view = [view.x, view.y, view.x + view.width, view.y + view.height];
        let pdf = pdf.map(|i| cfill::BorderImage {
            x: i.x,
            y: i.y,
            scale: i.scale,
            width: i.width,
            height: i.height,
            coverage: i.coverage,
        });
        FillStroke {
            inner: Arc::new(Mutex::new(self.editor().begin_fill(
                (x, y),
                view,
                &settings,
                pdf,
            ))),
        }
    }

    /// Keeps the fill as one object under the ink. `null` when nothing was
    /// painted. One undo step.
    #[napi]
    pub fn commit_fill(
        &self,
        fill: &FillStroke,
        color: String,
        opacity: f64,
    ) -> Result<Option<CanvasObject>> {
        let rings = lock(&fill.inner).outline();
        Ok(self
            .editor()
            .add_fill(&rings, &color, opacity)
            .map_err(to_js_error)?
            .map(Into::into))
    }

    #[napi]
    pub fn erase_fills(
        &self,
        path: Vec<InkPoint>,
        radius: f64,
        precise: bool,
        filter: EraseFilter,
    ) -> PageChange {
        self.editor()
            .erase_fills(&path_points(&path), radius, precise, &filter.to_core())
            .into()
    }
}

#[napi]
pub fn fill_outline(json: String) -> Vec<f64> {
    cfill::view_path_json(&json)
        .into_iter()
        .map(f64::from)
        .collect()
}
