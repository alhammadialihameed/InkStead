// SPDX-License-Identifier: GPL-3.0-or-later

//! The open tabs of this device (M9): tabs, the split view and the
//! picture-in-picture window, kept in the private cache and not synced.

use inkstead_core as core;

use crate::{InkLibrary, InksteadError};

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct WorkspaceTab {
    /// Item path (relative to the library root).
    pub path: String,
    /// The notebook page (or PDF page index) to show, when known.
    pub page: Option<String>,
}

#[derive(Clone, Debug, PartialEq, uniffi::Record)]
pub struct Workspace {
    /// The open tabs, in order.
    pub tabs: Vec<WorkspaceTab>,
    /// The tab in front (the first pane of a split view).
    pub active: u32,
    /// The tab in the second pane of a split view, if split.
    pub split: Option<u32>,
    /// The share of the width of the first pane, from 0.2 to 0.8.
    pub split_ratio: f32,
    /// The tab in the floating picture-in-picture window, if any.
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
            split_ratio: w.split_ratio,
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
            split_ratio: w.split_ratio,
            pip: w.pip,
        }
    }
}

#[uniffi::export]
impl InkLibrary {
    /// This device's tabs as last saved, at their items' current paths.
    /// Tabs of deleted items are left out.
    pub fn workspace(&self) -> Result<Workspace, InksteadError> {
        self.with(|lib| Ok(lib.workspace()?.into()))
    }

    /// Saves this device's tabs. Repeated tabs are merged, indices out of
    /// range are reset and the ratio is clamped; returns what was saved.
    pub fn set_workspace(&self, workspace: Workspace) -> Result<Workspace, InksteadError> {
        self.with(|lib| Ok(lib.set_workspace(workspace.into())?.into()))
    }

    /// The tabs of one window (M9, a second window on iPad). `window` is
    /// the app's id for it; "" is the main window, the same as
    /// `workspace()`.
    pub fn window_workspace(&self, window: String) -> Result<Workspace, InksteadError> {
        self.with(|lib| Ok(lib.window_workspace(&window)?.into()))
    }

    /// Saves the tabs of one window; a window other than the main one is
    /// remembered for `workspace_windows()`.
    pub fn set_window_workspace(
        &self,
        window: String,
        workspace: Workspace,
    ) -> Result<Workspace, InksteadError> {
        self.with(|lib| Ok(lib.set_window_workspace(&window, workspace.into())?.into()))
    }

    /// The windows besides the main one with saved tabs, oldest first.
    pub fn workspace_windows(&self) -> Vec<String> {
        self.with(|lib| lib.workspace_windows())
    }

    /// Forgets a window the person closed.
    pub fn close_workspace_window(&self, window: String) -> Result<(), InksteadError> {
        self.with(|lib| Ok(lib.close_workspace_window(&window)?))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn workspace_round_trips() {
        let dir = tempfile::tempdir().unwrap();
        let data = tempfile::tempdir().unwrap();
        let lib = crate::open_library_with(
            dir.path().to_string_lossy().into_owned(),
            data.path().to_string_lossy().into_owned(),
            Some(crate::new_device_id()),
        )
        .unwrap();
        assert!(lib.workspace().unwrap().tabs.is_empty());
        let note = lib.create_note("".into(), "Plan".into()).unwrap();
        let saved = lib
            .set_workspace(Workspace {
                tabs: vec![
                    WorkspaceTab {
                        path: note.path.clone(),
                        page: None,
                    },
                    WorkspaceTab {
                        path: note.path.clone(),
                        page: None,
                    },
                ],
                active: 1,
                split: None,
                split_ratio: 0.9,
                pip: None,
            })
            .unwrap();
        assert_eq!(saved.tabs.len(), 1);
        assert_eq!(saved.active, 0);
        assert_eq!(saved.split_ratio, 0.8);
        assert_eq!(lib.workspace().unwrap(), saved);

        let side = lib
            .set_window_workspace(
                "side".into(),
                Workspace {
                    tabs: vec![WorkspaceTab {
                        path: note.path.clone(),
                        page: None,
                    }],
                    active: 0,
                    split: None,
                    split_ratio: 0.5,
                    pip: None,
                },
            )
            .unwrap();
        assert_eq!(lib.window_workspace("side".into()).unwrap(), side);
        assert_eq!(lib.window_workspace("".into()).unwrap(), saved);
        assert_eq!(lib.workspace_windows(), ["side"]);
        lib.close_workspace_window("side".into()).unwrap();
        assert!(lib.workspace_windows().is_empty());
        assert!(lib.window_workspace("a/b".into()).is_err());
    }
}
