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
}
