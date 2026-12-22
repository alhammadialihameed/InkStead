// SPDX-License-Identifier: GPL-3.0-or-later

//! Derived files as blobs (M5): recognized handwriting next to a page
//! (`p-<ULID>.text.json`), OCR of a notebook picture
//! (`assets/<hash>.<ext>.ocr.json`) and OCR of a library file
//! (`X.pdf.ocr.json`). Other devices get them so they need not recognize
//! the same page again. Transcripts are derived files too: `audio/r_<ULID>
//! .vtt` and `.transcript.json` in a notebook, and `X.vtt` and
//! `X.transcript.json` next to a voice note `X.m4a`.
//!
//! Unlike assets, a derived file changes when its page is recognized
//! again. Each device remembers per file the content it last agreed on
//! with the manifest, so it can tell its own newer result (give it a new
//! reference) from one that arrived (put it in place). When both changed,
//! this device's result wins: either is a valid result, and the next
//! recognition replaces it anyway.

use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;

use serde::{Deserialize, Serialize};

use super::blobs::{Keys, MAX_BLOB, blob_id, valid_id};
use super::trace;
use crate::error::Result;
use crate::ids::{ItemId, PageId};
use crate::library::{ChangeKind, Library};
use crate::manifest::BlobRef;
use crate::recognize::files::{OCR_SUFFIX, TEXT_SUFFIX};
use crate::tree::ItemKind;
use crate::util::write_atomic;

const STATE_FILE: &str = "derived.json";

/// The derived files of one item.
struct Set {
    item: ItemId,
    /// Library path of the item.
    path: String,
    /// Folder that holds the files; names are relative to it.
    dir: PathBuf,
    /// For a library file: its name, the only base its OCR may have.
    file_name: Option<String>,
    refs: BTreeMap<String, BlobRef>,
}

impl Set {
    fn name_ok(&self, name: &str) -> bool {
        match &self.file_name {
            Some(file) => {
                name.strip_suffix(OCR_SUFFIX) == Some(file.as_str())
                    || crate::speech::sidecar::is_transcript_of(name, file)
            }
            None => {
                if let Some(page) = name.strip_suffix(TEXT_SUFFIX) {
                    // `p-` and a 26-character ULID.
                    page.len() == 28 && PageId::parse(page).is_ok()
                } else if let Some(asset) = name.strip_suffix(OCR_SUFFIX) {
                    crate::assets::is_asset_src(asset)
                } else if let Some(file) = name.strip_prefix("audio/") {
                    // M5: the transcript of a recording.
                    crate::speech::sidecar::audio_names_for(file)
                        .iter()
                        .any(|a| crate::audio::id_of_file(a).is_some())
                } else {
                    false
                }
            }
        }
    }

    /// Derived files on disk.
    fn local(&self) -> Vec<String> {
        let mut out = Vec::new();
        if let Some(file) = &self.file_name {
            let mut names = vec![format!("{file}{OCR_SUFFIX}")];
            // M5: the transcript of an audio file (a voice note).
            if let Some(stem) = file
                .strip_suffix(".m4a")
                .or_else(|| file.strip_suffix(".aac"))
            {
                names.push(format!("{stem}.{}", crate::speech::sidecar::VTT_EXT));
                names.push(format!("{stem}{}", crate::speech::sidecar::JSON_SUFFIX));
            }
            for name in names {
                if self.dir.join(&name).is_file() {
                    out.push(name);
                }
            }
            return out;
        }
        for sub in ["", crate::assets::DIR, crate::audio::DIR] {
            let Ok(entries) = fs::read_dir(self.dir.join(sub)) else {
                continue;
            };
            for e in entries.filter_map(|e| e.ok()) {
                let Some(n) = e.file_name().to_str().map(str::to_owned) else {
                    continue;
                };
                let name = if sub.is_empty() {
                    n
                } else {
                    format!("{sub}/{n}")
                };
                if self.name_ok(&name) && e.file_type().is_ok_and(|t| t.is_file()) {
                    out.push(name);
                }
            }
        }
        out
    }

    fn key(&self, name: &str) -> String {
        format!("{}/{name}", self.item.as_str())
    }

    fn ref_ok(&self, name: &str, blob: &BlobRef) -> bool {
        self.name_ok(name) && valid_id(&blob.id) && blob.size <= MAX_BLOB
    }
}

fn sets(lib: &Library) -> Vec<Set> {
    let tree = lib.tree();
    let mut out = Vec::new();
    for (id, path) in &tree.paths {
        let Some(entry) = tree.entry(id) else {
            continue;
        };
        if entry.trashed_at.is_some() {
            continue;
        }
        let abs = crate::paths::fs_path(lib.root(), path);
        let (dir, file_name) = match entry.kind {
            ItemKind::Notebook => (abs, None),
            ItemKind::File => {
                let Some(name) = abs.file_name().and_then(|n| n.to_str()).map(str::to_owned) else {
                    continue;
                };
                let Some(parent) = abs.parent() else { continue };
                (parent.to_owned(), Some(name))
            }
            _ => continue,
        };
        out.push(Set {
            item: id.clone(),
            path: path.clone(),
            dir,
            file_name,
            refs: lib.manifest.derived(id),
        });
    }
    out
}

/// What this device last agreed on for a file.
#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
struct Agreed {
    blob: String,
    /// BLAKE3 of the plaintext, to see a local change without the keys.
    hash: String,
}

type State = BTreeMap<String, Agreed>;

fn state_path(lib: &Library) -> Option<PathBuf> {
    lib.data_dir().map(|d| d.join(STATE_FILE))
}

fn load(lib: &Library) -> State {
    state_path(lib)
        .and_then(|p| fs::read(p).ok())
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or_default()
}

fn save(lib: &Library, state: &State) {
    let Some(path) = state_path(lib) else { return };
    if let Some(dir) = path.parent() {
        let _ = fs::create_dir_all(dir);
    }
    if let Ok(bytes) = serde_json::to_vec(state) {
        let _ = write_atomic(&path, &bytes);
    }
}

fn plain_hash(bytes: &[u8]) -> String {
    blake3::hash(bytes).to_hex().to_string()
}

/// Gives derived files that are new or changed here a new reference.
/// True when the manifest changed.
pub(crate) fn assign_refs(lib: &Library, keys: &Keys, stopped: &dyn Fn() -> bool) -> Result<bool> {
    let mut state = load(lib);
    let mut changed = false;
    for set in sets(lib) {
        let mut new_refs = Vec::new();
        for name in set.local() {
            let path = set.dir.join(&name);
            let Ok(bytes) = fs::read(&path) else { continue };
            if bytes.is_empty() || bytes.len() as u64 > MAX_BLOB {
                continue;
            }
            let id = blob_id(keys, &bytes);
            let key = set.key(&name);
            let agreed = state.get(&key);
            match set.refs.get(&name) {
                Some(r) if r.id == id => {}
                // Unchanged here since the last agreement, and the manifest
                // moved on: a newer result from another device, which
                // `place` puts in.
                Some(_) if agreed.is_some_and(|a| a.blob == id) => continue,
                _ => {
                    new_refs.push((
                        name.clone(),
                        BlobRef {
                            id: id.clone(),
                            size: bytes.len() as u64,
                        },
                    ));
                }
            }
            state.insert(
                key,
                Agreed {
                    blob: id,
                    hash: plain_hash(&bytes),
                },
            );
        }
        if !new_refs.is_empty() {
            let _guard = lib.lock_tree();
            if stopped() {
                return Ok(changed);
            }
            if lib
                .manifest
                .set_derived(&set.item, &new_refs, crate::crdt::origin::LOCAL_UI)
            {
                lib.commit_manifest()?;
                changed = true;
            }
        }
    }
    save(lib, &state);
    Ok(changed)
}

/// Whether this device's file is the one the manifest names.
fn in_place(set: &Set, name: &str, blob: &BlobRef, state: &State) -> bool {
    crate::vault::files::file_exists(&set.dir.join(name))
        && state.get(&set.key(name)).is_some_and(|a| a.blob == blob.id)
}

/// Adds derived blobs this device lacks to `out`.
pub(crate) fn wanted(lib: &Library, out: &mut BTreeMap<String, BlobRef>) {
    let state = load(lib);
    for set in sets(lib) {
        for (name, blob) in &set.refs {
            if !set.ref_ok(name, blob)
                || out.contains_key(&blob.id)
                || in_place(&set, name, blob, &state)
                || lib.blob_file(&blob.id).is_some()
            {
                continue;
            }
            out.insert(blob.id.clone(), blob.clone());
        }
    }
}

/// Adds derived blobs this device can give to `out`.
pub(crate) fn local_refs(lib: &Library, out: &mut BTreeMap<String, BlobRef>) {
    let state = load(lib);
    for set in sets(lib) {
        for (name, blob) in &set.refs {
            if set.ref_ok(name, blob)
                && (in_place(&set, name, blob, &state) || lib.blob_file(&blob.id).is_some())
            {
                out.insert(blob.id.clone(), blob.clone());
            }
        }
    }
}

/// The plaintext of derived blob `id`, from its file.
pub(crate) fn source(lib: &Library, keys: &Keys, id: &str) -> Option<Vec<u8>> {
    for set in sets(lib) {
        for (name, blob) in &set.refs {
            if blob.id != id || !set.name_ok(name) {
                continue;
            }
            if let Ok(bytes) = fs::read(set.dir.join(name))
                && blob_id(keys, &bytes) == id
            {
                return Some(bytes);
            }
        }
    }
    None
}

/// Puts arrived derived files in place, unless this device changed its
/// own copy since the last agreement (then its result is sent instead).
pub(crate) fn place(lib: &Library) {
    let mut state = load(lib);
    let mut dirty = false;
    for set in sets(lib) {
        let mut placed = false;
        for (name, blob) in &set.refs {
            if !set.ref_ok(name, blob) || in_place(&set, name, blob, &state) {
                continue;
            }
            let Some(from) = lib.blob_file(&blob.id) else {
                continue;
            };
            let dest = set.dir.join(name);
            let key = set.key(name);
            if crate::vault::files::file_exists(&dest)
                && crate::vault::files::read_file(&dest).map_or(true, |local| {
                    state.get(&key).is_none_or(|a| a.hash != plain_hash(&local))
                })
            {
                continue;
            }
            let Ok(bytes) = fs::read(&from) else { continue };
            if let Some(dir) = dest.parent()
                && fs::create_dir_all(dir).is_ok()
                && write_atomic(&dest, &bytes).is_ok()
            {
                state.insert(
                    key,
                    Agreed {
                        blob: blob.id.clone(),
                        hash: plain_hash(&bytes),
                    },
                );
                dirty = true;
                placed = true;
            }
        }
        if placed {
            trace::event("derived_placed", format_args!("item={}", set.path));
            lib.notify(ChangeKind::Document, Some(set.path.clone()));
        }
    }
    if dirty {
        save(lib, &state);
    }
}

#[cfg(test)]
pub(crate) fn names_for_test(dir: &std::path::Path, file_name: Option<&str>) -> Vec<String> {
    let set = Set {
        item: ItemId::generate(),
        path: String::new(),
        dir: dir.to_owned(),
        file_name: file_name.map(str::to_owned),
        refs: BTreeMap::new(),
    };
    let mut names = set.local();
    names.sort();
    names
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_derived_names_count() {
        let dir = tempfile::tempdir().unwrap();
        let d = dir.path();
        let page = PageId::generate();
        fs::create_dir_all(d.join("assets")).unwrap();
        fs::create_dir_all(d.join("audio")).unwrap();
        for name in [
            format!("{}.text.json", page.as_str()),
            "p-bad.text.json".into(),
            "book.json".into(),
            "assets/0123456789abcdef.png.ocr.json".into(),
            "assets/notes.txt.ocr.json".into(),
            "Scan.pdf.ocr.json".into(),
            "audio/r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.vtt".into(),
            "audio/r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.transcript.json".into(),
            "audio/r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.m4a".into(),
            "audio/notes.vtt".into(),
            "2026-10-25 091402.vtt".into(),
            "2026-10-25 091402.transcript.json".into(),
        ] {
            fs::write(d.join(name), "{}").unwrap();
        }
        assert_eq!(
            names_for_test(d, None),
            vec![
                "assets/0123456789abcdef.png.ocr.json".to_owned(),
                "audio/r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.transcript.json".to_owned(),
                "audio/r_01JB9W6Q3K7Z8X9Y0A1B2C3D4E.vtt".to_owned(),
                format!("{}.text.json", page.as_str()),
            ]
        );
        assert_eq!(
            names_for_test(d, Some("2026-10-25 091402.m4a")),
            vec![
                "2026-10-25 091402.transcript.json".to_owned(),
                "2026-10-25 091402.vtt".to_owned(),
            ]
        );
        assert_eq!(
            names_for_test(d, Some("Scan.pdf")),
            vec!["Scan.pdf.ocr.json".to_owned()]
        );
        assert!(names_for_test(d, Some("Other.pdf")).is_empty());
    }
}
