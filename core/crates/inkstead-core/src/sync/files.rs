// SPDX-License-Identifier: GPL-3.0-or-later

//! Library files that change (SYN-18): a PDF saved again, a picture edited
//! in another app. See `docs/formats/sync-client.md` (Files).
//!
//! A reference in the manifest says which bytes a file has, but not which
//! of two contents is the newer one. So each device remembers per file the
//! content it last held (`files.json` in the app data), and a reference
//! names the contents it came after (`was`). With both, a device can tell:
//!
//! - its own file changed: it gets a new reference, after the old one;
//! - the reference moved on: the new bytes are fetched and put in place;
//! - both happened: the bytes here go into a conflict copy next to the file
//!   first. Bytes that no other device has are never written over.

use std::collections::BTreeMap;
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use super::blobs::{Keys, MAX_BLOB, blob_id, id_of_file, valid_id};
use super::trace;
use crate::error::{Error, IoContext, Result};
use crate::ids::ItemId;
use crate::library::{ChangeKind, DEVICE_NAME_KEY, Library};
use crate::manifest::{BlobRef, Entry};
use crate::materialize::copy_hashed;
use crate::tree::ItemKind;
use crate::util::{mtime_ms, write_atomic};

const STATE_FILE: &str = "files.json";
/// How many earlier contents a reference names.
const LINEAGE: usize = 32;

/// The content of a file this device last held.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
struct Held {
    blob: String,
    /// The file on disk with that content.
    size: u64,
    mtime: i64,
    /// Made here: another device may not have it, unless a reference says
    /// it came after it.
    mine: bool,
    /// The contents `blob` came after, newest first.
    was: Vec<String>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
struct State {
    /// Which keys the ids were made with (a new sync space has new ones).
    keys: String,
    files: BTreeMap<String, Held>,
}

fn state_path(lib: &Library) -> Option<PathBuf> {
    lib.data_dir().map(|d| d.join(STATE_FILE))
}

fn load(lib: &Library) -> State {
    state_path(lib)
        .and_then(|p| fs::read(p).ok())
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default()
}

fn save(lib: &Library, state: &State) -> Result<()> {
    let Some(path) = state_path(lib) else {
        return Ok(());
    };
    let bytes = serde_json::to_vec(state).map_err(|e| Error::Sync(e.to_string()))?;
    write_atomic(&path, &bytes)
}

fn keys_mark(keys: &Keys) -> String {
    blob_id(keys, b"inkstead-files-state-v1")
}

/// Whether the provider of a cloud folder library brings the files itself:
/// writing them here too would make it keep two of each.
fn provider_brings_files(lib: &Library) -> bool {
    lib.cloud().is_some()
}

/// The file items with a file on disk, with that file.
fn on_disk(lib: &Library) -> Vec<(Entry, String, PathBuf, fs::Metadata)> {
    let tree = lib.tree();
    let mut out = Vec::new();
    for (id, rel) in &tree.paths {
        let Some(entry) = tree.entry(id).filter(|e| e.kind == ItemKind::File) else {
            continue;
        };
        let abs = crate::paths::fs_path(lib.root(), rel);
        if let Ok(meta) = fs::metadata(&abs)
            && meta.is_file()
        {
            out.push((entry.clone(), rel.clone(), abs, meta));
        }
    }
    out
}

/// `newest` and what came before it, without doubles.
fn lineage(newest: &str, before: &[String]) -> Vec<String> {
    let mut out = vec![newest.to_owned()];
    for id in before {
        if !out.contains(id) && out.len() < LINEAGE {
            out.push(id.clone());
        }
    }
    out
}

/// What to do about a file whose content here is `local`.
#[derive(Debug, PartialEq, Eq)]
enum Step {
    /// Remember it as this.
    Remember { mine: bool, was: Vec<String> },
    /// Give it a new reference, which came after these.
    Refer { was: Vec<String> },
    /// Nothing to remember or send.
    Leave,
}

fn step(local: &str, held: Option<&Held>, named: Option<&BlobRef>, named_was: &[String]) -> Step {
    let after_local = named_was.iter().any(|w| w == local);
    match (held, named) {
        // An older build took the reference away because its file changed,
        // and names its new content in a moment.
        (Some(h), None) if h.blob == local => Step::Leave,
        (Some(h), None) => Step::Refer {
            was: lineage(&h.blob, &h.was),
        },
        (None, None) => Step::Refer { was: Vec::new() },
        (Some(h), Some(r)) if r.id == local => Step::Remember {
            mine: h.mine && h.blob == local,
            was: named_was.to_vec(),
        },
        (None, Some(r)) if r.id == local => Step::Remember {
            mine: false,
            was: named_was.to_vec(),
        },
        // Seen for the first time and not what the manifest names. Only a
        // reference that came after it says that others have these bytes.
        (None, Some(_)) => Step::Remember {
            mine: !after_local,
            was: Vec::new(),
        },
        // The new reference did not get into the manifest (the app closed).
        (Some(h), Some(r)) if h.blob == local => {
            if h.mine && !after_local && h.was.contains(&r.id) {
                Step::Refer { was: h.was.clone() }
            } else {
                Step::Leave
            }
        }
        // Changed here, after what the manifest names.
        (Some(h), Some(r)) if h.blob == r.id => Step::Refer {
            was: lineage(&r.id, named_was),
        },
        // Changed here and on another device.
        (Some(_), Some(_)) => Step::Remember {
            mine: !after_local,
            was: Vec::new(),
        },
    }
}

/// Gives file items that are new or changed here a reference to their
/// content. True when the manifest changed.
pub(crate) fn assign_refs(lib: &Library, keys: &Keys) -> Result<bool> {
    let mark = keys_mark(keys);
    // Reading the files takes a while: before the locks.
    let known = load(lib);
    let mut read = Vec::new();
    for (entry, rel, abs, meta) in on_disk(lib) {
        if meta.len() > MAX_BLOB || (entry.trashed_at.is_some() && entry.blob.is_some()) {
            continue;
        }
        let (size, mtime) = (meta.len(), mtime_ms(&meta));
        let held = known.files.get(entry.id.as_str());
        let same = held.is_some_and(|h| h.size == size && h.mtime == mtime);
        let id = match held {
            Some(h) if same && known.keys == mark => h.blob.clone(),
            _ => {
                // A change made outside Inkstead counts once the library has
                // read it in (in a cloud folder, once it has settled).
                if entry.blob.is_some()
                    && lib
                        .cache
                        .file(&rel)
                        .is_none_or(|r| r.size != size || r.mtime != mtime)
                {
                    continue;
                }
                let Some(id) = id_of_file(keys, &abs) else {
                    continue;
                };
                // Changed while it was read: the next pass looks again.
                if fs::metadata(&abs).map_or(true, |m| m.len() != size || mtime_ms(&m) != mtime) {
                    continue;
                }
                id
            }
        };
        read.push((entry.id, id, size, mtime));
    }

    let _files = lib.files_state.lock().unwrap_or_else(|e| e.into_inner());
    let mut state = load(lib);
    let before = state.clone();
    let old = (state.keys != mark).then(|| std::mem::take(&mut state.files));
    state.keys = mark;
    let _tree = lib.lock_tree();
    let tree = lib.tree();
    let mut refs: Vec<(ItemId, BlobRef, Vec<String>)> = Vec::new();
    for (item, local, size, mtime) in read {
        let Some(entry) = tree.entry(&item).filter(|e| e.kind == ItemKind::File) else {
            continue;
        };
        // A reference this device made in an earlier sync space says
        // nothing in this one.
        let stale = old.as_ref().is_some_and(|o| {
            o.get(item.as_str())
                .is_some_and(|h| entry.blob.as_ref().is_some_and(|b| b.id == h.blob))
        });
        let named = entry.blob.as_ref().filter(|_| !stale);
        let held = state.files.get(item.as_str());
        let (mine, was) = match step(&local, held, named, &entry.blob_was) {
            Step::Leave => continue,
            Step::Remember { mine, was } => (mine, was),
            Step::Refer { was } => {
                let blob = BlobRef {
                    id: local.clone(),
                    size,
                };
                refs.push((item.clone(), blob, was.clone()));
                (true, was)
            }
        };
        state.files.insert(
            item.as_str().to_owned(),
            Held {
                blob: local,
                size,
                mtime,
                mine,
                was,
            },
        );
    }
    state
        .files
        .retain(|id, _| ItemId::parse(id).is_ok_and(|id| tree.entry(&id).is_some()));
    // First what is held, then the manifest: when the app closes in
    // between, `step` sees that the reference is still to be made.
    if state != before {
        save(lib, &state)?;
    }
    let mut changed = false;
    for (item, blob, was) in &refs {
        changed |= lib
            .manifest
            .set_file_blob(item, blob, was, crate::crdt::origin::LOCAL_UI);
    }
    if changed {
        lib.commit_manifest()?;
    }
    Ok(changed)
}

/// What this device holds, to ask about many files at once.
pub(crate) struct Holding {
    state: State,
    by_provider: bool,
}

impl Holding {
    pub(crate) fn of(lib: &Library) -> Self {
        Holding {
            state: load(lib),
            by_provider: provider_brings_files(lib),
        }
    }

    /// Whether the file on disk of `entry` is older than its reference, as
    /// far as this device knows.
    pub(crate) fn behind(&self, entry: &Entry) -> bool {
        !self.by_provider
            && entry.trashed_at.is_none()
            && entry.blob.as_ref().is_some_and(|b| {
                self.state
                    .files
                    .get(entry.id.as_str())
                    .is_some_and(|h| h.blob != b.id)
            })
    }
}

/// Puts the new content of files that changed on another device in place.
pub(crate) fn place(lib: &Library, keys: &Keys) {
    if provider_brings_files(lib) {
        return;
    }
    let holding = Holding::of(lib);
    for (entry, rel, _, _) in on_disk(lib) {
        if !holding.behind(&entry) {
            continue;
        }
        match place_one(lib, keys, &entry.id, &rel) {
            Ok(true) => {
                trace::event("file_replaced", format_args!("path={rel}"));
                lib.notify(ChangeKind::Document, Some(rel));
            }
            Ok(false) => {}
            Err(e) => trace::event("file_not_replaced", format_args!("path={rel} error={e}")),
        }
    }
}

/// A hidden file next to the one it is for, gone again unless it was moved.
struct Hidden(PathBuf);

impl Hidden {
    fn next_to(abs: &Path) -> Option<Self> {
        let name = abs.file_name()?.to_str()?;
        Some(Hidden(abs.with_file_name(format!(
            ".{name}.{}.inkstead-tmp",
            crate::util::hex(&super::crypto::random::<4>())
        ))))
    }
}

impl Drop for Hidden {
    fn drop(&mut self) {
        let _ = fs::remove_file(&self.0);
    }
}

fn place_one(lib: &Library, keys: &Keys, item: &ItemId, rel: &str) -> Result<bool> {
    let _files = lib.files_state.lock().unwrap_or_else(|e| e.into_inner());
    let mut state = load(lib);
    if state.keys != keys_mark(keys) {
        return Ok(false);
    }
    let abs = crate::paths::fs_path(lib.root(), rel);
    let tree = lib.tree();
    let (Some(entry), Some(held)) = (tree.entry(item), state.files.get(item.as_str())) else {
        return Ok(false);
    };
    let Some(blob) = entry.blob.clone().filter(|b| valid_id(&b.id)) else {
        return Ok(false);
    };
    let Some(from) = lib.blob_file(&blob.id) else {
        return Ok(false);
    };
    let Ok(seen) = fs::metadata(&abs) else {
        return Ok(false);
    };
    // Always the bytes themselves here, not their size and time: they are
    // about to be written over.
    let Some(local) = id_of_file(keys, &abs) else {
        return Ok(false);
    };
    let after_local = entry.blob_was.contains(&local);
    if local == held.blob && held.mine && !after_local && held.was.contains(&blob.id) {
        // This device's reference still has to be made (see `step`).
        return Ok(false);
    }
    let was = entry.blob_was.clone();
    if local != blob.id {
        let keep = !after_local && (held.mine || local != held.blob);
        // Copied before the tree lock, which changes from other devices
        // wait for; under it they are only moved.
        let Some(next) = Hidden::next_to(&abs) else {
            return Ok(false);
        };
        copy_hashed(&from, &next.0).at(&next.0)?;
        if id_of_file(keys, &next.0).as_deref() != Some(blob.id.as_str()) {
            return Ok(false);
        }
        let kept = if keep {
            let Some(copy) = Hidden::next_to(&abs) else {
                return Ok(false);
            };
            copy_hashed(&abs, &copy.0).at(&copy.0)?;
            if id_of_file(keys, &copy.0).as_deref() != Some(local.as_str()) {
                return Ok(false);
            }
            Some(copy)
        } else {
            None
        };

        let _tree = lib.lock_tree();
        let now = lib.tree();
        let unmoved = now.paths.get(item).is_some_and(|p| p == rel)
            && now
                .entry(item)
                .is_some_and(|e| e.trashed_at.is_none() && e.blob.as_ref() == Some(&blob));
        let unchanged = fs::metadata(&abs)
            .is_ok_and(|m| m.len() == seen.len() && m.modified().ok() == seen.modified().ok());
        if !unmoved || !unchanged {
            // The next pass looks again.
            return Ok(false);
        }
        if let Some(copy) = &kept {
            let to = free_conflict_name(lib, rel);
            fs::rename(&copy.0, crate::paths::fs_path(lib.root(), &to)).at(&copy.0)?;
            lib.register_new(&to, ItemKind::File, None)?;
        }
        fs::rename(&next.0, &abs).at(&abs)?;
        lib.record_files(rel, ItemKind::File);
        crate::document::source_arrived(lib, rel);
    }
    let Ok(meta) = fs::metadata(&abs) else {
        return Ok(false);
    };
    state.files.insert(
        item.as_str().to_owned(),
        Held {
            blob: blob.id,
            size: meta.len(),
            mtime: mtime_ms(&meta),
            mine: false,
            was,
        },
    );
    save(lib, &state)?;
    Ok(local != state.files[item.as_str()].blob)
}

/// A name for the bytes that were here, next to the file.
fn free_conflict_name(lib: &Library, rel: &str) -> String {
    let device = lib.cache.get_str(DEVICE_NAME_KEY).unwrap_or_default();
    let mut at = crate::util::now_ms();
    loop {
        let name = crate::cloudfolder::conflict_copy_name(rel, &device, at);
        if fs::symlink_metadata(crate::paths::fs_path(lib.root(), &name)).is_err()
            && lib.id_locked(&name).is_none()
        {
            return name;
        }
        // The name has the minute in it.
        at += 60_000;
    }
}

/// The id of a file's content, read bit by bit.
pub(super) fn hash_file(mut hasher: blake3::Hasher, path: &Path) -> Option<String> {
    let mut file = fs::File::open(path).ok()?;
    let mut buf = vec![0u8; 1 << 20];
    loop {
        let n = file.read(&mut buf).ok()?;
        if n == 0 {
            return Some(crate::util::hex(hasher.finalize().as_bytes()));
        }
        hasher.update(&buf[..n]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn held(blob: &str, mine: bool, was: &[&str]) -> Held {
        Held {
            blob: blob.into(),
            mine,
            was: list(was),
            ..Held::default()
        }
    }

    fn list(ids: &[&str]) -> Vec<String> {
        ids.iter().map(|s| (*s).to_owned()).collect()
    }

    fn named(id: &str) -> BlobRef {
        BlobRef {
            id: id.into(),
            size: 1,
        }
    }

    #[test]
    fn a_change_here_is_referred_to_after_what_was_there() {
        assert_eq!(
            step(
                "b",
                Some(&held("a", false, &["o"])),
                Some(&named("a")),
                &list(&["o"])
            ),
            Step::Refer {
                was: list(&["a", "o"])
            }
        );
    }

    #[test]
    fn a_reference_that_moved_on_is_left_to_be_put_in_place() {
        assert_eq!(
            step(
                "a",
                Some(&held("a", true, &[])),
                Some(&named("b")),
                &list(&["a"])
            ),
            Step::Leave
        );
    }

    #[test]
    fn a_change_on_both_sides_stays_this_devices_own() {
        assert_eq!(
            step(
                "c",
                Some(&held("a", false, &[])),
                Some(&named("b")),
                &list(&["a"])
            ),
            Step::Remember {
                mine: true,
                was: vec![]
            }
        );
    }

    #[test]
    fn a_reference_that_did_not_get_saved_is_made_again() {
        let state = held("b", true, &["a", "o"]);
        assert_eq!(
            step("b", Some(&state), Some(&named("a")), &list(&["o"])),
            Step::Refer {
                was: list(&["a", "o"])
            }
        );
        // But not when the other content came after this one.
        assert_eq!(
            step("b", Some(&state), Some(&named("a")), &list(&["b", "a"])),
            Step::Leave
        );
    }

    #[test]
    fn a_file_seen_for_the_first_time_is_its_own_unless_the_reference_came_after_it() {
        assert_eq!(
            step("a", None, Some(&named("b")), &[]),
            Step::Remember {
                mine: true,
                was: vec![]
            }
        );
        assert_eq!(
            step("a", None, Some(&named("b")), &list(&["a"])),
            Step::Remember {
                mine: false,
                was: vec![]
            }
        );
    }

    #[test]
    fn an_older_build_that_took_the_reference_away_is_waited_for() {
        assert_eq!(
            step("a", Some(&held("a", false, &[])), None, &[]),
            Step::Leave
        );
        assert_eq!(step("a", None, None, &[]), Step::Refer { was: vec![] });
    }

    #[test]
    fn a_lineage_has_no_doubles_and_an_end() {
        let long: Vec<String> = (0..100).map(|i| i.to_string()).collect();
        let l = lineage("5", &long);
        assert_eq!(l.len(), LINEAGE);
        assert_eq!(l.iter().filter(|i| *i == "5").count(), 1);
    }
}
