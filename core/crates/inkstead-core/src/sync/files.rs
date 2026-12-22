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
/// An older build takes a reference away when its file changed and makes a
/// new one a moment later. When none came for this long (ms), this device
/// names what it has.
const UNNAMED_MS: i64 = 10 * 60_000;
/// When the content a reference names did not come for this long (ms), no
/// device can send it (a device that is gone, a reference from an earlier
/// sync space), and this device names its own change.
const UNSENT_MS: i64 = 3 * 24 * 60 * 60_000;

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
    /// Which keys `blob` was made with: a new sync space has new ones.
    keys: String,
    /// Since when (Unix ms) the manifest names no content for the file.
    unnamed: i64,
    /// The content the manifest names that this device waits for, while it
    /// has a change of its own, and since when (Unix ms).
    unsent: Option<(String, i64)>,
}

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
struct State {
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

/// Whether the reference with the contents `was` came after `local` here,
/// so that whoever made it had these bytes. Not when `local` is an older
/// content put back after `base`, and the reference came after `base` too:
/// then the two changed the file at the same time.
fn came_after(was: &[String], local: &str, base: Option<&str>) -> bool {
    let place = |id: &str| was.iter().position(|w| w == id);
    let Some(at) = place(local) else {
        return false;
    };
    base.filter(|b| *b != local)
        .and_then(place)
        .is_none_or(|b| b > at)
}

/// What to do about a file whose content here is `local`.
#[derive(Clone, Debug, PartialEq, Eq)]
enum Step {
    /// Remember it as this.
    Remember { mine: bool, was: Vec<String> },
    /// Give it a new reference, which came after these.
    Refer { was: Vec<String> },
    /// The manifest names nothing for it: wait for another device to.
    Await,
    /// Nothing to remember or send.
    Leave,
}

fn step(
    local: &str,
    held: Option<&Held>,
    named: Option<&BlobRef>,
    named_was: &[String],
    downloaded: bool,
) -> Step {
    match (held, named) {
        // An older build took the reference away because its file changed,
        // and names its new content in a moment.
        (Some(h), None) if h.blob == local => Step::Await,
        (Some(h), None) => Step::Refer {
            was: lineage(&h.blob, &h.was),
        },
        (None, None) => Step::Refer { was: Vec::new() },
        (Some(h), Some(r)) if r.id == local => Step::Remember {
            mine: h.mine && h.blob == local,
            was: named_was.to_vec(),
        },
        // Seen for the first time. What did not come from another device
        // may be nowhere else, also when it is what the manifest names.
        (None, Some(r)) if r.id == local => Step::Remember {
            mine: !downloaded,
            was: named_was.to_vec(),
        },
        // Only a reference that came after it says that others have it.
        (None, Some(_)) => Step::Remember {
            mine: !came_after(named_was, local, None),
            was: Vec::new(),
        },
        // The new reference did not get into the manifest (the app closed).
        (Some(h), Some(r)) if h.blob == local => {
            if h.not_named_yet(r, named_was) {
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
        (Some(h), Some(_)) => Step::Remember {
            mine: !came_after(named_was, local, Some(&h.blob)),
            was: lineage(&h.blob, &h.was),
        },
    }
}

impl Held {
    /// Whether the reference in the manifest came after this content.
    fn is_before(&self, named_was: &[String]) -> bool {
        came_after(named_was, &self.blob, self.was.first().map(String::as_str))
    }

    /// Whether this device changed the file after what the manifest names,
    /// and its reference is still to be made.
    fn not_named_yet(&self, named: &BlobRef, named_was: &[String]) -> bool {
        self.mine && self.was.contains(&named.id) && !self.is_before(named_was)
    }
}

/// Takes the references of the files on this device away. What it remembers
/// of them stays: it tells the references of files in the trash apart (see
/// [`assign_refs`]). True when the manifest changed.
pub(super) fn forget_refs(lib: &Library) -> bool {
    let mut changed = false;
    for (entry, ..) in on_disk(lib) {
        if entry.blob.is_some() {
            changed |= lib
                .manifest
                .set_blob(&entry.id, None, crate::crdt::origin::LOCAL_UI);
        }
    }
    changed
}

/// Waits for the content `named` that did not come yet, while the file has
/// a change of this device that it does not come after. The change gets a
/// reference once that took [`UNSENT_MS`]. The other content is not in it: a
/// device that has it after all keeps it in a conflict copy.
fn unsent(
    todo: Step,
    held: Option<&Held>,
    named: &BlobRef,
    named_was: &[String],
    now: i64,
) -> (Step, Option<(String, i64)>) {
    let was = match (&todo, held) {
        (Step::Remember { mine: true, was }, _) => was.clone(),
        (Step::Leave, Some(h)) if h.mine && !h.is_before(named_was) => h.was.clone(),
        _ => return (todo, None),
    };
    let since = held
        .and_then(|h| h.unsent.as_ref())
        .filter(|(id, _)| *id == named.id)
        .map_or(now, |(_, since)| *since);
    if now - since < UNSENT_MS {
        return (todo, Some((named.id.clone(), since)));
    }
    let was = was.into_iter().filter(|id| *id != named.id).collect();
    (Step::Refer { was }, None)
}

/// Gives file items that are new or changed here a reference to their
/// content. True when the manifest changed.
pub(crate) fn assign_refs(lib: &Library, keys: &Keys, stopped: &dyn Fn() -> bool) -> Result<bool> {
    let mark = keys_mark(keys);
    // Reading the files takes a while: before the locks.
    let known = load(lib);
    let mut read = Vec::new();
    for (entry, rel, abs, meta) in on_disk(lib) {
        if meta.len() > MAX_BLOB || (entry.trashed_at.is_some() && entry.blob.is_some()) {
            continue;
        }
        let (size, mtime) = (meta.len(), mtime_ms(&meta));
        let held = known
            .files
            .get(entry.id.as_str())
            .filter(|h| h.keys == mark);
        let id = match held {
            Some(h) if h.size == size && h.mtime == mtime => h.blob.clone(),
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
    let _tree = lib.lock_tree();
    if stopped() {
        return Ok(false);
    }
    let tree = lib.tree();
    let now = crate::util::now_ms();
    let mut refs: Vec<(ItemId, BlobRef, Vec<String>)> = Vec::new();
    for (item, local, size, mtime) in read {
        let Some(entry) = tree.entry(&item).filter(|e| e.kind == ItemKind::File) else {
            continue;
        };
        // Another file by now (moved, changed, or put in place): what was
        // read says nothing about it. The next pass looks again.
        if !tree.paths.get(&item).is_some_and(|rel| {
            fs::metadata(crate::paths::fs_path(lib.root(), rel))
                .is_ok_and(|m| m.len() == size && mtime_ms(&m) == mtime)
        }) {
            continue;
        }
        let known = state.files.get(item.as_str()).cloned();
        let known = known.as_ref();
        let held = known.filter(|h| h.keys == mark);
        // A reference this device made in an earlier sync space says
        // nothing in this one.
        let named = entry
            .blob
            .as_ref()
            .filter(|b| !known.is_some_and(|h| h.keys != mark && h.blob == b.id));
        let downloaded = lib.blob_file(&local).is_some();
        let mut todo = step(&local, held, named, &entry.blob_was, downloaded);
        if todo == Step::Await {
            let Some(h) = state.files.get_mut(item.as_str()) else {
                continue;
            };
            if h.unnamed == 0 {
                h.unnamed = now;
            }
            if now - h.unnamed < UNNAMED_MS {
                continue;
            }
            todo = Step::Refer { was: h.was.clone() };
        }
        let mut waits = None;
        if let Some(r) = named.filter(|r| r.id != local && lib.blob_file(&r.id).is_none()) {
            (todo, waits) = unsent(todo, held, r, &entry.blob_was, now);
        }
        if todo == Step::Leave
            && let Some(h) = state.files.get_mut(item.as_str())
        {
            h.unsent = waits;
            continue;
        }
        let (mine, was) = match todo {
            Step::Leave | Step::Await => continue,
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
                keys: mark.clone(),
                unnamed: 0,
                unsent: waits,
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
    /// `None` when files are not put in place here: without sync, or in a
    /// cloud folder.
    keys: Option<String>,
}

impl Holding {
    pub(crate) fn of(lib: &Library) -> Self {
        Holding {
            state: load(lib),
            keys: lib
                .sync_engine()
                .filter(|_| !provider_brings_files(lib))
                .and_then(|e| super::blobs::keys(&e.config()))
                .map(|k| keys_mark(&k)),
        }
    }

    /// Whether the file on disk of `entry` is older than its reference, as
    /// far as this device knows.
    pub(crate) fn behind(&self, entry: &Entry) -> bool {
        entry.trashed_at.is_none()
            && entry.blob.as_ref().is_some_and(|b| {
                self.state
                    .files
                    .get(entry.id.as_str())
                    .is_some_and(|h| h.blob != b.id && self.keys.as_ref() == Some(&h.keys))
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
                trace::event("file_replaced", format_args!("item={}", entry.id));
                lib.notify(ChangeKind::Document, Some(rel));
            }
            Ok(false) => {}
            Err(e) => trace::event(
                "file_not_replaced",
                format_args!("item={} error={e}", entry.id),
            ),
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
    let mark = keys_mark(keys);
    let abs = crate::paths::fs_path(lib.root(), rel);
    let tree = lib.tree();
    let Some(entry) = tree.entry(item) else {
        return Ok(false);
    };
    let Some(held) = state
        .files
        .get(item.as_str())
        .filter(|h| h.keys == mark)
        .cloned()
    else {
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
    let was = entry.blob_was.clone();
    let recorded = local == held.blob;
    if recorded && held.not_named_yet(&blob, &was) {
        return Ok(false);
    }
    if local != blob.id {
        let keep = if recorded {
            held.mine && !held.is_before(&was)
        } else {
            !came_after(&was, &local, Some(&held.blob))
        };
        // Copied before the tree lock, which changes from other devices
        // wait for; under it they are only moved.
        let Some((next, next_hash)) = copied(keys, &from, &abs, &blob.id)? else {
            return Ok(false);
        };
        let kept = if keep {
            let Some(copy) = copied(keys, &abs, &abs, &local)? else {
                return Ok(false);
            };
            Some(copy)
        } else {
            None
        };

        let _tree = lib.lock_tree();
        // Looked up first: it can take a while, and the file is checked last.
        let to = kept.as_ref().map(|_| free_conflict_name(lib, rel));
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
        let conflict = match (&kept, &to) {
            (Some((copy, hash)), Some(to)) => {
                let path = crate::paths::fs_path(lib.root(), to);
                fs::rename(&copy.0, &path).at(&path)?;
                Some((path, to, hash))
            }
            _ => None,
        };
        if let Err(e) = fs::rename(&next.0, &abs) {
            // The file stays as it was, so there is nothing to keep apart:
            // another copy at every try would never end.
            if let Some((path, ..)) = &conflict {
                let _ = fs::remove_file(path);
            }
            return Err(e).at(&abs);
        }
        record(lib, rel, &abs, next_hash);
        if let Some((path, to, hash)) = conflict {
            lib.register_entry(to, ItemKind::File, None)?;
            record(lib, to, &path, *hash);
        }
        crate::document::source_arrived(lib, rel);
    }
    let Ok(meta) = fs::metadata(&abs) else {
        return Ok(false);
    };
    let replaced = local != blob.id;
    state.files.insert(
        item.as_str().to_owned(),
        Held {
            blob: blob.id,
            size: meta.len(),
            mtime: mtime_ms(&meta),
            mine: false,
            was,
            keys: mark,
            unnamed: 0,
            unsent: None,
        },
    );
    save(lib, &state)?;
    Ok(replaced)
}

/// A hidden copy of `from` next to `beside`, with the hash the library's
/// file record has; `None` when it is not the content `id`.
fn copied(keys: &Keys, from: &Path, beside: &Path, id: &str) -> Result<Option<(Hidden, [u8; 32])>> {
    let Some(copy) = Hidden::next_to(beside) else {
        return Ok(None);
    };
    let hash = copy_hashed(from, &copy.0).at(&copy.0)?;
    Ok((id_of_file(keys, &copy.0).as_deref() == Some(id)).then_some((copy, hash)))
}

/// Tells the library that `rel` has the content it was just given, without
/// reading it again under the tree lock.
fn record(lib: &Library, rel: &str, abs: &Path, hash: [u8; 32]) {
    if let Ok(meta) = fs::metadata(abs) {
        let _ = lib.cache.set_file(
            rel,
            &crate::cache::FileRecord {
                size: meta.len(),
                mtime: mtime_ms(&meta),
                hash,
                base: None,
            },
        );
    }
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

    /// [`step`] for bytes that did not come from another device.
    fn next(local: &str, held: Option<&Held>, name: Option<&str>, was: &[&str]) -> Step {
        let named = name.map(named);
        step(local, held, named.as_ref(), &list(was), false)
    }

    #[test]
    fn a_content_nobody_sends_gives_way_to_the_change_here() {
        // Changed here while the manifest names "x", which never comes.
        let h = held("b", true, &["a"]);
        let (step, waits) = unsent(Step::Leave, Some(&h), &named("x"), &[], 1_000);
        assert_eq!(
            (step, waits.clone()),
            (Step::Leave, Some(("x".into(), 1_000)))
        );
        let h = Held { unsent: waits, ..h };
        let late = 1_000 + UNSENT_MS;
        let (step, waits) = unsent(Step::Leave, Some(&h), &named("x"), &[], late - 1);
        assert_eq!((step, waits), (Step::Leave, h.unsent.clone()));
        // "x" is not among the contents it came after: it was never here.
        let refer = |ids: &[&str]| (Step::Refer { was: list(ids) }, None);
        assert_eq!(
            unsent(Step::Leave, Some(&h), &named("x"), &[], late),
            refer(&["a"])
        );
        // Changed once more: the wait goes on. Another reference: anew.
        let again = remember(true, &["b", "a"]);
        assert_eq!(
            unsent(again.clone(), Some(&h), &named("x"), &[], late),
            refer(&["b", "a"])
        );
        assert_eq!(
            unsent(again.clone(), Some(&h), &named("y"), &[], late),
            (again, Some(("y".into(), late)))
        );
        // An older content than the one named never takes its place.
        assert_eq!(
            unsent(Step::Leave, Some(&h), &named("x"), &list(&["b", "a"]), late),
            (Step::Leave, None)
        );
        let theirs = held("a", false, &[]);
        assert_eq!(
            unsent(Step::Leave, Some(&theirs), &named("x"), &[], late),
            (Step::Leave, None)
        );
    }

    fn remember(mine: bool, was: &[&str]) -> Step {
        Step::Remember {
            mine,
            was: list(was),
        }
    }

    fn refer(was: &[&str]) -> Step {
        Step::Refer { was: list(was) }
    }

    #[test]
    fn a_change_here_is_referred_to_after_what_was_there() {
        let a = held("a", false, &["o"]);
        assert_eq!(next("b", Some(&a), Some("a"), &["o"]), refer(&["a", "o"]));
    }

    #[test]
    fn a_reference_that_moved_on_is_left_to_be_put_in_place() {
        let a = held("a", true, &[]);
        assert_eq!(next("a", Some(&a), Some("b"), &["a"]), Step::Leave);
        assert!(a.is_before(&list(&["a"])));
    }

    #[test]
    fn a_change_on_both_sides_stays_this_devices_own() {
        let a = held("a", false, &[]);
        assert_eq!(
            next("c", Some(&a), Some("b"), &["a"]),
            remember(true, &["a"])
        );
    }

    #[test]
    fn a_reference_that_did_not_get_saved_is_made_again() {
        let b = held("b", true, &["a", "o"]);
        assert_eq!(next("b", Some(&b), Some("a"), &["o"]), refer(&["a", "o"]));
        // But not when the other content came after this one.
        assert_eq!(next("b", Some(&b), Some("a"), &["b", "a"]), Step::Leave);
    }

    #[test]
    fn an_older_content_put_back_is_a_change_like_any_other() {
        // Everyone had b, which came after a. This device put a back while
        // another one made c from b, and c is what the manifest names.
        let back = held("a", true, &["b", "a"]);
        assert!(!back.is_before(&list(&["b", "a"])));
        // Not recorded yet, it is the same.
        let b = held("b", false, &["a"]);
        assert_eq!(
            next("a", Some(&b), Some("c"), &["b", "a"]),
            remember(true, &["b", "a"])
        );
        // Made from the a that was put back: that device had it.
        assert!(back.is_before(&list(&["a", "b"])));
    }

    #[test]
    fn a_file_seen_for_the_first_time_is_its_own_unless_others_have_it() {
        assert_eq!(next("a", None, Some("b"), &[]), remember(true, &[]));
        assert_eq!(next("a", None, Some("b"), &["a"]), remember(false, &[]));
        assert_eq!(next("a", None, Some("a"), &["o"]), remember(true, &["o"]));
        let from_another = step("a", None, Some(&named("a")), &list(&["o"]), true);
        assert_eq!(from_another, remember(false, &["o"]));
    }

    #[test]
    fn an_older_build_that_took_the_reference_away_is_waited_for() {
        let a = held("a", false, &[]);
        assert_eq!(next("a", Some(&a), None, &[]), Step::Await);
        assert_eq!(next("a", None, None, &[]), refer(&[]));
    }

    #[test]
    fn a_lineage_has_no_doubles_and_an_end() {
        let long: Vec<String> = (0..100).map(|i| i.to_string()).collect();
        let l = lineage("5", &long);
        assert_eq!(l.len(), LINEAGE);
        assert_eq!(l.iter().filter(|i| *i == "5").count(), 1);
    }
}
