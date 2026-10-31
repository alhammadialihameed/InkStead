// SPDX-License-Identifier: GPL-3.0-or-later

//! A working copy of a folder the app can't reach by path (M8): Android's
//! Storage Access Framework gives a tree URI, not a folder. The library is
//! opened in cloud folder mode in app storage, and the app copies changes
//! both ways. The core plans the copying; the app does it with the
//! platform's file calls and reports each step. See
//! `docs/cloud-folders.md`, "Android".
//!
//! Rules, per file, against what both sides looked like after the last run
//! (`<app-data>/libraries/<id>/mirror.json`):
//!
//! - changed on one side only: copied to the other side;
//! - gone on one side and unchanged on the other: deleted there too;
//! - changed on both: a file the core rebuilds from the log (notes, pages,
//!   `book.json`, `.inkstead/`) is pulled and merged by the next rescan;
//!   any other file is kept twice, this device's version under a conflict
//!   name;
//! - this device's own log folder only goes out, other devices' log folders
//!   only come in, and `.inkstead/local/` stays here.

use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::Path;

use serde::{Deserialize, Serialize};

use crate::cloudfolder::{conflict_copy_name, is_placeholder_name, rebuilt_from_log};
use crate::error::{Error, IoContext, Result};
use crate::library::Library;
use crate::util::{mtime_ms, write_atomic};

const MIRROR_FILE: &str = "mirror.json";

/// A file or folder in the other place, as the app listed it. `path` is
/// relative to the picked folder, with `/`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct RemoteFile {
    pub path: String,
    pub is_dir: bool,
    pub size: u64,
    pub modified_ms: i64,
}

/// What to do for one path.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum MirrorAction {
    /// Copy the file from the other place to the working copy.
    Pull,
    /// Copy the file from the working copy to the other place.
    Push,
    /// Delete the file or folder in the working copy.
    DeleteHere,
    /// Delete the file or folder in the other place.
    DeleteThere,
    /// Make the folder in the other place.
    MakeFolderThere,
    /// Make the folder in the working copy.
    MakeFolderHere,
    /// Changed on both sides: copy the working copy's file to `copy` here
    /// and in the other place, then pull `path`. Report it, and the copy
    /// as a `Push` of `copy`.
    KeepBoth,
}

/// One step of a plan, in the order to do them.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct MirrorStep {
    pub action: MirrorAction,
    pub path: String,
    /// For `KeepBoth`: the conflict copy's path.
    pub copy: Option<String>,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
struct Fp {
    size: u64,
    mtime: i64,
}

#[derive(Clone, Copy, Debug, Default, Serialize, Deserialize)]
struct Known {
    here: Fp,
    there: Fp,
}

#[derive(Debug, Default, Serialize, Deserialize)]
struct MirrorState {
    v: u32,
    files: BTreeMap<String, Known>,
    folders: BTreeSet<String>,
}

/// Paths that never leave the device or are not files of the library.
fn skipped(path: &str) -> bool {
    let name = path.rsplit('/').next().unwrap_or(path);
    path == ".inkstead/local"
        || path.starts_with(".inkstead/local/")
        || name.ends_with(".inkstead-tmp")
        || is_placeholder_name(name)
}

/// The device folder a log path belongs to: `.inkstead/crdt/<device>/...`.
fn log_device(path: &str) -> Option<&str> {
    path.strip_prefix(".inkstead/crdt/")?.split('/').next()
}

impl Library {
    fn mirror_path(&self) -> Result<std::path::PathBuf> {
        let dir = self.app_data_dir().ok_or_else(|| {
            Error::InvalidArgument("a mirrored library needs the app data folder".into())
        })?;
        Ok(dir.join("libraries").join(self.id()).join(MIRROR_FILE))
    }

    fn mirror_state(&self) -> Result<MirrorState> {
        let path = self.mirror_path()?;
        Ok(fs::read(&path)
            .ok()
            .and_then(|b| serde_json::from_slice(&b).ok())
            .unwrap_or_default())
    }

    fn save_mirror_state(&self, state: &MirrorState) -> Result<()> {
        let path = self.mirror_path()?;
        if let Some(dir) = path.parent() {
            fs::create_dir_all(dir).at(dir)?;
        }
        let bytes = serde_json::to_vec(state)
            .map_err(|e| Error::InvalidArgument(format!("mirror state: {e}")))?;
        write_atomic(&path, &bytes)
    }

    /// The working copy's files and folders.
    fn local_files(&self) -> (BTreeMap<String, Fp>, BTreeSet<String>) {
        fn walk(
            root: &Path,
            rel: &str,
            files: &mut BTreeMap<String, Fp>,
            dirs: &mut BTreeSet<String>,
        ) {
            let dir = if rel.is_empty() {
                root.to_path_buf()
            } else {
                root.join(rel)
            };
            for e in fs::read_dir(dir).into_iter().flatten().flatten() {
                let Some(name) = e.file_name().to_str().map(str::to_owned) else {
                    continue;
                };
                let child = crate::paths::join(rel, &name);
                if skipped(&child) {
                    continue;
                }
                let Ok(meta) = e.metadata() else { continue };
                if meta.is_dir() {
                    dirs.insert(child.clone());
                    walk(root, &child, files, dirs);
                } else if meta.is_file() {
                    files.insert(
                        child,
                        Fp {
                            size: meta.len(),
                            mtime: mtime_ms(&meta),
                        },
                    );
                }
            }
        }
        let mut files = BTreeMap::new();
        let mut dirs = BTreeSet::new();
        walk(self.root(), "", &mut files, &mut dirs);
        (files, dirs)
    }

    /// Plans one mirror run from the app's listing of the other place.
    /// `device_name` names this device in conflict copies.
    pub fn mirror_plan(&self, remote: &[RemoteFile], device_name: &str) -> Result<Vec<MirrorStep>> {
        let state = self.mirror_state()?;
        let (here, here_dirs) = self.local_files();
        let mut there: BTreeMap<String, Fp> = BTreeMap::new();
        let mut there_dirs: BTreeSet<String> = BTreeSet::new();
        for r in remote {
            let path = r.path.trim_matches('/').to_owned();
            if path.is_empty() || skipped(&path) {
                continue;
            }
            if r.is_dir {
                there_dirs.insert(path);
            } else {
                there.insert(
                    path,
                    Fp {
                        size: r.size,
                        mtime: r.modified_ms,
                    },
                );
            }
        }
        // Folders on both sides count as synced, so a later delete on one
        // side reaches the other.
        let both: BTreeSet<String> = here_dirs.intersection(&there_dirs).cloned().collect();
        if !both.is_subset(&state.folders) {
            let mut state = self.mirror_state()?;
            state.folders.extend(both);
            state.v = 1;
            self.save_mirror_state(&state)?;
        }
        let state = self.mirror_state()?;
        let me = self.device_id().as_str();
        let mut folders = Vec::new();
        let mut steps = Vec::new();
        let mut deletes = Vec::new();
        let step = |action, path: &str| MirrorStep {
            action,
            path: path.to_owned(),
            copy: None,
        };

        // Folders to make, parents first (BTreeSet order).
        for d in here_dirs.difference(&there_dirs) {
            if !state.folders.contains(d) {
                folders.push(step(MirrorAction::MakeFolderThere, d));
            }
        }
        for d in there_dirs.difference(&here_dirs) {
            if !state.folders.contains(d) {
                folders.push(step(MirrorAction::MakeFolderHere, d));
            }
        }

        let paths: BTreeSet<&String> = here.keys().chain(there.keys()).collect();
        for path in paths {
            let (h, t, s) = (here.get(path), there.get(path), state.files.get(path));
            if let Some(device) = log_device(path) {
                let own = device == me;
                match (own, h, t) {
                    (true, Some(h), t) => {
                        if t.is_none() || s.is_none_or(|s| s.here != *h) {
                            steps.push(step(MirrorAction::Push, path));
                        }
                    }
                    (true, None, Some(_)) => deletes.push(step(MirrorAction::DeleteThere, path)),
                    (false, h, Some(t)) => {
                        if h.is_none() || s.is_none_or(|s| s.there != *t) {
                            steps.push(step(MirrorAction::Pull, path));
                        }
                    }
                    (false, Some(_), None) => deletes.push(step(MirrorAction::DeleteHere, path)),
                    _ => {}
                }
                continue;
            }
            match (h, t, s) {
                (Some(_), None, Some(s)) if Some(&s.here) == h => {
                    deletes.push(step(MirrorAction::DeleteHere, path));
                }
                (Some(_), None, _) => steps.push(step(MirrorAction::Push, path)),
                (None, Some(_), Some(s)) if Some(&s.there) == t => {
                    deletes.push(step(MirrorAction::DeleteThere, path));
                }
                (None, Some(_), _) => steps.push(step(MirrorAction::Pull, path)),
                (Some(h), Some(t), s) => {
                    let here_changed = s.is_none_or(|s| s.here != *h);
                    let there_changed = s.is_none_or(|s| s.there != *t);
                    match (here_changed, there_changed) {
                        (false, false) => {}
                        (true, false) => steps.push(step(MirrorAction::Push, path)),
                        (false, true) => steps.push(step(MirrorAction::Pull, path)),
                        (true, true) => {
                            if rebuilt_from_log(path) || (s.is_none() && h.size == t.size) {
                                steps.push(step(MirrorAction::Pull, path));
                            } else {
                                steps.push(MirrorStep {
                                    action: MirrorAction::KeepBoth,
                                    path: path.clone(),
                                    copy: Some(conflict_copy_name(path, device_name, h.mtime)),
                                });
                            }
                        }
                    }
                }
                (None, None, _) => {}
            }
        }

        // Folders gone on one side that were there before, once their
        // files are gone too. Deepest first.
        let deleted: BTreeSet<&str> = deletes.iter().map(|s| s.path.as_str()).collect();
        let mut folder_deletes = Vec::new();
        for d in state.folders.iter().rev() {
            let within = |files: &BTreeMap<String, Fp>| {
                files
                    .keys()
                    .any(|f| f.starts_with(&format!("{d}/")) && !deleted.contains(f.as_str()))
            };
            match (here_dirs.contains(d), there_dirs.contains(d)) {
                (true, false) if !within(&here) => {
                    folder_deletes.push(step(MirrorAction::DeleteHere, d));
                }
                (false, true) if !within(&there) => {
                    folder_deletes.push(step(MirrorAction::DeleteThere, d));
                }
                _ => {}
            }
        }
        folders.extend(steps);
        folders.extend(deletes);
        folders.extend(folder_deletes);
        Ok(folders)
    }

    /// Records a step the app did. `remote` is the file in the other place
    /// as it is now (after a pull, push or keep-both), `None` when it is
    /// gone or a folder. Call [`Library::rescan`] after the run.
    pub fn mirror_done(&self, step: &MirrorStep, remote: Option<&RemoteFile>) -> Result<()> {
        let mut state = self.mirror_state()?;
        let here = |path: &str| {
            fs::metadata(crate::paths::fs_path(self.root(), path))
                .ok()
                .filter(|m| m.is_file())
                .map(|m| Fp {
                    size: m.len(),
                    mtime: mtime_ms(&m),
                })
        };
        let there = remote.map(|r| Fp {
            size: r.size,
            mtime: r.modified_ms,
        });
        let record = |path: &str, state: &mut MirrorState| match (here(path), there) {
            (Some(h), Some(t)) => {
                state
                    .files
                    .insert(path.to_owned(), Known { here: h, there: t });
            }
            _ => {
                state.files.remove(path);
            }
        };
        match step.action {
            MirrorAction::Pull | MirrorAction::Push | MirrorAction::KeepBoth => {
                record(&step.path, &mut state)
            }
            MirrorAction::DeleteHere | MirrorAction::DeleteThere => {
                let prefix = format!("{}/", step.path);
                state
                    .files
                    .retain(|p, _| p != &step.path && !p.starts_with(&prefix));
                state
                    .folders
                    .retain(|p| p != &step.path && !p.starts_with(&prefix));
            }
            MirrorAction::MakeFolderHere | MirrorAction::MakeFolderThere => {
                state.folders.insert(step.path.clone());
            }
        }
        state.v = 1;
        self.save_mirror_state(&state)
    }
}
