// SPDX-License-Identifier: GPL-3.0-or-later

//! The open tabs of this device (M9), the same API as the UniFFI bindings:
//! tabs, the split view and the picture-in-picture window, kept in the
//! private cache and not synced.

use inkstead_core as core;
use napi_derive_ohos::napi;
use napi_ohos::Result;

use crate::{InkLibrary, to_js_error};

#[napi(object)]
pub struct WorkspaceTab {
    pub path: String,
    pub page: Option<String>,
}

#[napi(object)]
pub struct Workspace {
    pub tabs: Vec<WorkspaceTab>,
    pub active: u32,
    pub split: Option<u32>,
    pub split_ratio: f64,
    pub pip: Option<u32>,
}

impl From<core::Workspace> for Workspace {
    fn from(w: core::Workspace) -> Self {
        Workspace {
            tabs: w
                .tabs
                .into_iter()
                .map(|t| WorkspaceTab {
                    path: t.path,
                    page: t.page,
                })
                .collect(),
            active: w.active,
            split: w.split,
            split_ratio: f64::from(w.split_ratio),
            pip: w.pip,
        }
    }
}

impl From<Workspace> for core::Workspace {
    fn from(w: Workspace) -> Self {
        core::Workspace {
            tabs: w
                .tabs
                .into_iter()
                .map(|t| core::WorkspaceTab {
                    path: t.path,
                    page: t.page,
                })
                .collect(),
            active: w.active,
            split: w.split,
            split_ratio: w.split_ratio as f32,
            pip: w.pip,
        }
    }
}

#[napi]
impl InkLibrary {
    /// This device's tabs as last saved, at their items' current paths.
    #[napi]
    pub fn workspace(&self) -> Result<Workspace> {
        self.with(|lib| lib.workspace().map(Into::into).map_err(to_js_error))
    }

    /// Saves this device's tabs, repaired; returns what was saved.
    #[napi]
    pub fn set_workspace(&self, workspace: Workspace) -> Result<Workspace> {
        self.with(|lib| {
            lib.set_workspace(workspace.into())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// The tabs of one window (M9, a second window on HarmonyOS); "" is
    /// the main window.
    #[napi]
    pub fn window_workspace(&self, window: String) -> Result<Workspace> {
        self.with(|lib| {
            lib.window_workspace(&window)
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// Saves the tabs of one window; returns what was saved.
    #[napi]
    pub fn set_window_workspace(&self, window: String, workspace: Workspace) -> Result<Workspace> {
        self.with(|lib| {
            lib.set_window_workspace(&window, workspace.into())
                .map(Into::into)
                .map_err(to_js_error)
        })
    }

    /// The windows besides the main one with saved tabs, oldest first.
    #[napi]
    pub fn workspace_windows(&self) -> Vec<String> {
        self.with(|lib| lib.workspace_windows())
    }

    /// Forgets a window the person closed.
    #[napi]
    pub fn close_workspace_window(&self, window: String) -> Result<()> {
        self.with(|lib| lib.close_workspace_window(&window).map_err(to_js_error))
    }
}
