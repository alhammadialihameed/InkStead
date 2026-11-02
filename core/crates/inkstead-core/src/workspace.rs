// SPDX-License-Identifier: GPL-3.0-or-later

//! The open tabs of this device (M9): which items are open as tabs, which
//! one is in front, the item shown beside it in a split view and the item
//! in the floating picture-in-picture window.
//!
//! The workspace belongs to the device, not the library, so it is kept in
//! the private cache (key `workspace`) and never synced. Each tab records
//! the manifest id of its item next to the path: a tab follows its item
//! when it is renamed or moved, here or on another device, and a tab whose
//! item is gone is dropped when the workspace is read.
//!
//! Each window of the app has its own tabs (M9, a second window on iPad
//! and HarmonyOS). The first window, [`MAIN_WINDOW`], keeps the key
//! `workspace`, so tabs saved before there were windows stay where they
//! were; every other window is kept under `workspace:<window id>`, and the
//! ids of those windows are listed, in the order they were first saved,
//! under `workspace.windows`, so the app can bring them back after a
//! restart and forget the ones the person closed.
//!
//! The stored value is JSON:
//!
//! ```json
//! {"tabs": [{"item": "i-...", "path": "Work/Plan.md", "page": "p-..."}],
//!  "active": 0, "split": 1, "ratio": 0.5, "pip": null}
//! ```

use serde_json::{Value, json};

use crate::error::{Error, Result};
use crate::ids::ItemId;
use crate::library::Library;
use crate::paths;
use crate::tree::ItemKind;

/// Cache key of the workspace of the main window.
const WORKSPACE_KEY: &str = "workspace";

/// Cache key of the list of the other windows.
const WINDOWS_KEY: &str = "workspace.windows";

/// The id of the app's first window; its tabs are the ones
/// [`Library::workspace`] reads.
pub const MAIN_WINDOW: &str = "";

/// Longest window id.
const MAX_WINDOW_ID: usize = 64;

/// Most windows kept besides the main one; saving one more forgets the
/// oldest.
pub const MAX_WINDOWS: usize = 16;

/// Most tabs a workspace keeps. Opening one more closes the leftmost tab
/// that is not on screen.
pub const MAX_TABS: usize = 24;

/// Narrowest share of the width either side of a split view gets.
pub const MIN_SPLIT_RATIO: f32 = 0.2;

/// A tab: an open note, notebook, document or other file.
#[derive(Clone, Debug, PartialEq)]
pub struct WorkspaceTab {
    /// Item path (relative to the library root).
    pub path: String,
    /// The notebook page (or a PDF page index) to show, when known.
    pub page: Option<String>,
}

/// The tabs of this device and what is on screen.
#[derive(Clone, Debug, PartialEq)]
pub struct Workspace {
    /// The open tabs, in order.
    pub tabs: Vec<WorkspaceTab>,
    /// The tab in front (in the first pane of a split view). Ignored when
    /// there are no tabs.
    pub active: u32,
    /// The tab in the second pane of a split view, if split.
    pub split: Option<u32>,
    /// The share of the width of the first pane, from 0.2 to 0.8.
    pub split_ratio: f32,
    /// The tab in the floating picture-in-picture window, if any.
    pub pip: Option<u32>,
}

impl Default for Workspace {
    fn default() -> Self {
        Workspace {
            tabs: Vec::new(),
            active: 0,
            split: None,
            split_ratio: 0.5,
            pip: None,
        }
    }
}

impl Workspace {
    /// Repairs a workspace from an app or an older version: drops empty and
    /// repeated paths (keeping the first), keeps at most [`MAX_TABS`] tabs,
    /// points `active`, `split` and `pip` at existing tabs, never shows one
    /// tab in two places and clamps the split ratio.
    pub fn normalized(mut self) -> Workspace {
        let index = |i: Option<u32>| i.map(|i| i as usize);
        let mut active = Some(self.active as usize);
        let mut split = index(self.split);
        let mut pip = index(self.pip);

        // Drop empty and repeated paths, moving the indices along.
        let mut kept: Vec<WorkspaceTab> = Vec::with_capacity(self.tabs.len());
        let mut remap: Vec<Option<usize>> = Vec::with_capacity(self.tabs.len());
        for tab in self.tabs.drain(..) {
            if tab.path.is_empty() {
                remap.push(None);
            } else if let Some(at) = kept.iter().position(|t| t.path == tab.path) {
                remap.push(Some(at));
            } else {
                remap.push(Some(kept.len()));
                kept.push(tab);
            }
        }
        let moved = |i: Option<usize>| i.and_then(|i| remap.get(i).copied().flatten());
        active = moved(active);
        split = moved(split);
        pip = moved(pip);

        // Too many tabs: close the leftmost ones not on screen.
        while kept.len() > MAX_TABS {
            let on_screen = |i: usize| [active, split, pip].contains(&Some(i));
            let Some(drop) = (0..kept.len()).find(|&i| !on_screen(i)) else {
                break;
            };
            kept.remove(drop);
            let shift = |i: Option<usize>| i.map(|i| if i > drop { i - 1 } else { i });
            active = shift(active);
            split = shift(split);
            pip = shift(pip);
        }

        let n = kept.len();
        let active = active.filter(|&i| i < n).unwrap_or(0);
        let split = split.filter(|&i| i < n && i != active);
        let pip = pip.filter(|&i| i < n && i != active && Some(i) != split);
        let ratio = if self.split_ratio.is_finite() {
            self.split_ratio
                .clamp(MIN_SPLIT_RATIO, 1.0 - MIN_SPLIT_RATIO)
        } else {
            0.5
        };
        Workspace {
            tabs: kept,
            active: active as u32,
            split: split.map(|i| i as u32),
            split_ratio: ratio,
            pip: pip.map(|i| i as u32),
        }
    }

    fn to_json(&self, ids: &[Option<ItemId>]) -> Value {
        let tabs: Vec<Value> = self
            .tabs
            .iter()
            .zip(ids)
            .map(|(tab, id)| {
                json!({
                    "item": id.as_ref().map(ItemId::to_string).unwrap_or_default(),
                    "path": tab.path,
                    "page": tab.page,
                })
            })
            .collect();
        json!({
            "tabs": tabs,
            "active": self.active,
            "split": self.split,
            "ratio": self.split_ratio,
            "pip": self.pip,
        })
    }
}

/// A stored tab: its item id (may be empty) and its path when saved.
struct StoredTab {
    item: String,
    tab: WorkspaceTab,
}

fn parse(text: &str) -> Option<(Vec<StoredTab>, Workspace)> {
    let value: Value = serde_json::from_str(text).ok()?;
    let index = |key: &str| value.get(key).and_then(Value::as_u64).map(|i| i as u32);
    let tabs = value
        .get("tabs")
        .and_then(Value::as_array)
        .map(|tabs| {
            tabs.iter()
                .map(|t| StoredTab {
                    item: t
                        .get("item")
                        .and_then(Value::as_str)
                        .unwrap_or_default()
                        .to_owned(),
                    tab: WorkspaceTab {
                        path: t
                            .get("path")
                            .and_then(Value::as_str)
                            .unwrap_or_default()
                            .to_owned(),
                        page: t
                            .get("page")
                            .and_then(Value::as_str)
                            .filter(|p| !p.is_empty())
                            .map(str::to_owned),
                    },
                })
                .collect()
        })
        .unwrap_or_default();
    let workspace = Workspace {
        tabs: Vec::new(),
        active: index("active").unwrap_or(0),
        split: index("split"),
        split_ratio: value
            .get("ratio")
            .and_then(Value::as_f64)
            .map_or(0.5, |r| r as f32),
        pip: index("pip"),
    };
    Some((tabs, workspace))
}

/// The cache key of a window's tabs. Window ids are the app's own (a scene
/// or ability id): letters, digits, `-` and `_`, at most 64 characters.
fn window_key(window: &str) -> Result<String> {
    if window == MAIN_WINDOW {
        return Ok(WORKSPACE_KEY.to_owned());
    }
    let valid = window.len() <= MAX_WINDOW_ID
        && window
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_');
    if !valid {
        return Err(Error::InvalidArgument(format!(
            "{window:?} is not a window id"
        )));
    }
    Ok(format!("{WORKSPACE_KEY}:{window}"))
}

impl Library {
    /// This device's tabs as they were last saved, with each tab at its
    /// item's current path. Tabs whose item is gone (deleted, or a folder
    /// now) are left out. The tabs of the main window; see
    /// [`Library::window_workspace`] for the others.
    pub fn workspace(&self) -> Result<Workspace> {
        self.window_workspace(MAIN_WINDOW)
    }

    /// Saves this device's tabs, repaired as [`Workspace::normalized`]
    /// does. Returns what was saved. The tabs of the main window.
    pub fn set_workspace(&self, workspace: Workspace) -> Result<Workspace> {
        self.set_window_workspace(MAIN_WINDOW, workspace)
    }

    /// The tabs of one window, as [`Library::workspace`] reads them. A
    /// window that never saved any has none.
    pub fn window_workspace(&self, window: &str) -> Result<Workspace> {
        let key = window_key(window)?;
        let Some((stored, mut workspace)) = self.cache.get_str(&key).as_deref().and_then(parse)
        else {
            return Ok(Workspace::default());
        };
        let tree = self.tree();
        workspace.tabs = stored
            .into_iter()
            .map(|StoredTab { item, mut tab }| {
                let moved = ItemId::parse(&item)
                    .ok()
                    .and_then(|id| tree.path(&id).map(str::to_owned));
                if let Some(path) = moved {
                    tab.path = path;
                }
                let live = self
                    .item(&tab.path)
                    .is_ok_and(|i| i.path == tab.path && i.kind != ItemKind::Folder);
                if !live {
                    tab.path.clear();
                }
                tab
            })
            .collect();
        Ok(workspace.normalized())
    }

    /// Saves the tabs of one window and, for a window other than the main
    /// one, adds it to [`Library::workspace_windows`]. An empty workspace
    /// is kept too: the window is still open, showing the library.
    pub fn set_window_workspace(&self, window: &str, workspace: Workspace) -> Result<Workspace> {
        let key = window_key(window)?;
        let mut workspace = workspace;
        for tab in &mut workspace.tabs {
            tab.path = paths::normalize(&tab.path).unwrap_or_default();
            tab.page = tab.page.take().filter(|p| !p.is_empty());
        }
        let workspace = workspace.normalized();
        let ids: Vec<Option<ItemId>> = workspace
            .tabs
            .iter()
            .map(|t| self.item_id(&t.path))
            .collect();
        let text = workspace.to_json(&ids).to_string();
        if self.cache.get_str(&key).as_deref() != Some(text.as_str()) {
            self.cache.set(&key, text.as_bytes())?;
        }
        if window != MAIN_WINDOW {
            let mut windows = self.workspace_windows();
            if !windows.iter().any(|w| w == window) {
                windows.push(window.to_owned());
                while windows.len() > MAX_WINDOWS {
                    let oldest = windows.remove(0);
                    self.cache.remove(&window_key(&oldest)?)?;
                }
                self.save_windows(&windows)?;
            }
        }
        Ok(workspace)
    }

    /// The windows besides the main one that have saved tabs, oldest
    /// first, for the app to open again after a restart.
    pub fn workspace_windows(&self) -> Vec<String> {
        self.cache
            .get_str(WINDOWS_KEY)
            .and_then(|text| serde_json::from_str::<Vec<String>>(&text).ok())
            .unwrap_or_default()
            .into_iter()
            .filter(|w| w != MAIN_WINDOW && window_key(w).is_ok())
            .collect()
    }

    /// Forgets a window the person closed: its tabs and its place in
    /// [`Library::workspace_windows`]. Closing the main window empties its
    /// tabs. Unknown windows are ignored.
    pub fn close_workspace_window(&self, window: &str) -> Result<()> {
        let key = window_key(window)?;
        self.cache.remove(&key)?;
        if window != MAIN_WINDOW {
            let mut windows = self.workspace_windows();
            let before = windows.len();
            windows.retain(|w| w != window);
            if windows.len() != before {
                self.save_windows(&windows)?;
            }
        }
        Ok(())
    }

    fn save_windows(&self, windows: &[String]) -> Result<()> {
        if windows.is_empty() {
            return self.cache.remove(WINDOWS_KEY);
        }
        let text = serde_json::to_string(windows).unwrap_or_default();
        self.cache.set(WINDOWS_KEY, text.as_bytes())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tab(path: &str) -> WorkspaceTab {
        WorkspaceTab {
            path: path.to_owned(),
            page: None,
        }
    }

    fn paths(w: &Workspace) -> Vec<&str> {
        w.tabs.iter().map(|t| t.path.as_str()).collect()
    }

    #[test]
    fn empty_workspace_stays_empty() {
        let w = Workspace {
            active: 3,
            split: Some(1),
            pip: Some(2),
            ..Default::default()
        }
        .normalized();
        assert_eq!(w, Workspace::default());
    }

    #[test]
    fn repeated_and_empty_paths_are_dropped() {
        let w = Workspace {
            tabs: vec![tab("a.md"), tab(""), tab("b.md"), tab("a.md"), tab("c.md")],
            active: 4,
            split: Some(3),
            split_ratio: 0.5,
            pip: Some(2),
        }
        .normalized();
        assert_eq!(paths(&w), ["a.md", "b.md", "c.md"]);
        assert_eq!(w.active, 2);
        // The repeat of a.md points at the first a.md.
        assert_eq!(w.split, Some(0));
        assert_eq!(w.pip, Some(1));
    }

    #[test]
    fn one_tab_is_never_in_two_places() {
        let w = Workspace {
            tabs: vec![tab("a.md"), tab("b.md")],
            active: 1,
            split: Some(1),
            split_ratio: 0.5,
            pip: Some(1),
        }
        .normalized();
        assert_eq!(w.active, 1);
        assert_eq!(w.split, None);
        assert_eq!(w.pip, None);

        let w = Workspace {
            tabs: vec![tab("a.md"), tab("b.md"), tab("c.md")],
            active: 0,
            split: Some(2),
            split_ratio: 0.5,
            pip: Some(2),
        }
        .normalized();
        assert_eq!((w.split, w.pip), (Some(2), None));
    }

    #[test]
    fn out_of_range_indices_are_reset() {
        let w = Workspace {
            tabs: vec![tab("a.md"), tab("b.md")],
            active: 7,
            split: Some(5),
            split_ratio: 0.5,
            pip: Some(2),
        }
        .normalized();
        assert_eq!((w.active, w.split, w.pip), (0, None, None));
    }

    #[test]
    fn ratio_is_clamped() {
        let ratio = |r: f32| {
            Workspace {
                split_ratio: r,
                ..Default::default()
            }
            .normalized()
            .split_ratio
        };
        assert_eq!(ratio(0.05), MIN_SPLIT_RATIO);
        assert_eq!(ratio(0.95), 1.0 - MIN_SPLIT_RATIO);
        assert_eq!(ratio(0.3), 0.3);
        assert_eq!(ratio(f32::NAN), 0.5);
    }

    #[test]
    fn too_many_tabs_close_the_leftmost_off_screen() {
        let tabs: Vec<WorkspaceTab> = (0..MAX_TABS + 3).map(|i| tab(&format!("{i}.md"))).collect();
        let w = Workspace {
            tabs,
            active: 0,
            split: Some(2),
            split_ratio: 0.5,
            pip: Some(4),
        }
        .normalized();
        assert_eq!(w.tabs.len(), MAX_TABS);
        // 1, 3 and 5 were closed; 0, 2 and 4 are on screen and stay.
        assert_eq!(&paths(&w)[..4], ["0.md", "2.md", "4.md", "6.md"]);
        assert_eq!((w.active, w.split, w.pip), (0, Some(1), Some(2)));
    }

    #[test]
    fn stored_json_round_trips() {
        let w = Workspace {
            tabs: vec![
                WorkspaceTab {
                    path: "a.md".into(),
                    page: Some("p-1".into()),
                },
                tab("b.ink"),
            ],
            active: 1,
            split: Some(0),
            split_ratio: 0.4,
            pip: None,
        };
        let text = w.to_json(&[None, None]).to_string();
        let (stored, mut back) = parse(&text).unwrap();
        back.tabs = stored.into_iter().map(|s| s.tab).collect();
        assert_eq!(back, w);
        assert!(parse("not json").is_none());
    }
}
