// SPDX-License-Identifier: GPL-3.0-or-later

//! Circle to lasso (PEN-35): a held loop that holds ink or objects selects
//! them instead of becoming ink. See `inkstead_core::edit::circle`.

use inkstead_core as core;

use crate::canvas::{SelectKinds, Selection};
use crate::ink::{InkPage, PenTool};

/// How far (pt) a loop may end from where it started and still close.
#[uniffi::export]
pub fn circle_to_lasso_close_pt() -> f32 {
    core::edit::circle::CLOSE_PT as f32
}

/// Whether circle to lasso works with `tool` (not tape; not the
/// highlighter while it fills within lines).
#[uniffi::export]
pub fn circle_to_lasso_allowed(tool: PenTool, fill_mode: bool) -> bool {
    core::edit::circle::tool_allows(&tool.into(), fill_mode)
}

#[uniffi::export]
impl InkPage {
    /// At the hold of a stroke (PEN-18's hold to shape): what the stroke's
    /// loop holds when it is a closed loop drawn with a tool that allows
    /// circle to lasso, by the lasso's rule (`mostly`, `kinds`). `None`:
    /// hold to shape goes on as before. `points` are `x0, y0, ...` in page
    /// pt.
    pub fn circle_to_lasso(
        &self,
        tool: PenTool,
        fill_mode: bool,
        points: Vec<f32>,
        mostly: bool,
        kinds: SelectKinds,
    ) -> Option<Selection> {
        let pts: Vec<(f64, f64)> = points
            .chunks_exact(2)
            .map(|p| (f64::from(p[0]), f64::from(p[1])))
            .collect();
        self.editor()
            .circle_to_lasso(&tool.into(), fill_mode, &pts, mostly, kinds.into())
            .map(Into::into)
    }
}
